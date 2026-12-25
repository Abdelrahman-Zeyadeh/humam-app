import 'dart:async';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../../core/data/user/duroos_prefs.dart';
import '../../core/text/arabic_normalizer.dart';
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import '../audio/quran_audio_handler.dart';
import '../audio/services/app_audio_coordinator.dart';
import 'duroos_audio_providers.dart';
import 'duroos_models.dart';
import 'duroos_repository.dart';

const _kDuroosSleepTimerMinutes = [10, 20, 30, 45, 60, 90];

/// شاشة تصفّح/تشغيل واحدة تخدم كِلا نوعي المصدر (islamweb وrss) —
/// islamweb قد يعطي تصنيفات فرعية (`lg`) تفتح نسخة جديدة من نفس
/// الشاشة، أو محاضرات مباشرة قابلة للتشغيل؛ rss يعطي محاضرات مباشرة
/// دائماً. **مشغّل صوت واحد مشترك بين كل نسخ الشاشة** (`duroosAudioPlayerProvider`
/// — راجعه لسبب هذا التصميم: منع تقاطع الصوت لو انتقلت بين شاشة عالِم
/// وتصنيفاته الفرعية أثناء التشغيل)، بنفس نمط تبديل التشغيل المستخدم
/// بـ`QuranRadioScreen` (`_togglePlay` + شريط سفلي عائم).
class DuroosLecturesScreen extends ConsumerStatefulWidget {
  const DuroosLecturesScreen({
    super.key,
    required this.source,
    required this.title,
    this.lg,
    this.initialLecture,
    this.initialSeekSeconds,
  });

  final DuroosSource source;
  final String title;

  /// التصنيف الحالي لـislamweb (يبدأ من `source.initialLg` عند أول فتح).
  final int? lg;

  /// محاضرة اختيارية لتشغيلها تلقائياً عند فتح الشاشة
  final DuroosLecture? initialLecture;

  /// ثانية البداية للاستئناف من حيث توقف المستمع
  final int? initialSeekSeconds;

  @override
  ConsumerState<DuroosLecturesScreen> createState() =>
      _DuroosLecturesScreenState();
}

class _DuroosLecturesScreenState extends ConsumerState<DuroosLecturesScreen> {
  final _repository = DuroosRepository();
  late final AudioPlayer _player;
  late Future<void> _future;
  StreamSubscription<PlayerState>? _playerStateSub;
  int _lastRecordedSec = -1;
  StreamSubscription<Duration>? _positionSub;
  bool _isPlaying = false;
  bool _isLoading = false;
  String? _lastCompletedKey;

  // الحالة المُحمَّلة تدريجياً — الصفحة الأولى تُعرَض فوراً ثم تُضاف بقية
  // الصفحات أثناء التمرير (راجع `_loadMore`). أرشيف إسلام ويب قد يبلغ ٣٤
  // صفحة لقسم واحد (نور على الدرب)، فانتظار تحميلها كلها قبل عرض أي شيء
  // كان يجعل أقساماً كاملة تبدو "ناقصة" أو معلّقة.
  List<DuroosCategory> _categories = const [];
  List<DuroosLecture> _lectures = const [];
  int _page = 1;
  int _lastPage = 1;
  bool _loadingMore = false;
  bool _moreFailed = false;
  late final ScrollController _scrollCtrl = ScrollController()
    ..addListener(_onScroll);

  // بحث محلي بعناوين محاضرات هذا العالِم/القسم — بطلب صريح ("ما ضفت قسم
  // البحث بالمحاضرات"). فلترة على القائمة المُحمَّلة أصلاً بلا أي طلب
  // شبكة إضافي (بعكس بحث عبر كل المشايخ معاً، يحتاج جلب قوائم الجميع
  // أولاً — خارج نطاق هذا الإصلاح، راجع التعليق أعلى `_buildSearchField`).
  final _lectureSearchCtrl = TextEditingController();
  String _lectureSearchQuery = '';

  @override
  void initState() {
    super.initState();
    // `ref` غير متاح بمُهيِّئ حقل (قبل ربط الودجت بالشجرة) — لازم تُقرأ
    // القيم من الـprovider هون بـinitState، لا بتعريف الحقل مباشرة.
    _player = ref.read(duroosAudioPlayerProvider);
    _future = _loadInitial();
    // المشغّل مشترك (راجع duroosAudioPlayerProvider) — حالته الحالية قد
    // تعكس محاضرة بدأت شاشة أخرى تشغيلها بالفعل، لذا نقرأها فوراً بدل
    // انتظار أول حدث بالبث فقط.
    _isPlaying =
        _player.playing && _player.processingState != ProcessingState.completed;
    _isLoading =
        _player.processingState == ProcessingState.loading ||
        _player.processingState == ProcessingState.buffering;
    _playerStateSub = _player.playerStateStream.listen((state) {
      if (!mounted) return;
      final completed = state.processingState == ProcessingState.completed;
      setState(() {
        _isPlaying = state.playing && !completed;
        _isLoading =
            state.processingState == ProcessingState.loading ||
            state.processingState == ProcessingState.buffering;
      });
      if (completed) {
        final active = ref.read(activeDuroosLectureProvider);
        if (active != null && _lastCompletedKey != active.playbackKey) {
          _lastCompletedKey = active.playbackKey;
          final idx = _lectures.indexWhere(
            (l) => l.playbackKey == active.playbackKey,
          );
          if (idx >= 0 && idx + 1 < _lectures.length) {
            unawaited(_togglePlay(_lectures[idx + 1]));
          }
        }
      }
    });

    // تسجيل تقدم الاستماع دورياً لتمكين الاستئناف بدقة
    _positionSub = _player.positionStream.listen((pos) {
      if (!mounted) return;
      final active = ref.read(activeDuroosLectureProvider);
      if (active == null) return;
      final durationSecs = _player.duration?.inSeconds ?? 0;
      final currentSecs = pos.inSeconds;
      if (currentSecs > 3 &&
          currentSecs != _lastRecordedSec &&
          currentSecs % 4 == 0) {
        _lastRecordedSec = currentSecs;
        ref
            .read(duroosHistoryProvider.notifier)
            .recordProgress(
              id: active.playbackKey,
              title: active.title,
              scholarName: widget.source.title,
              audioUrl: active.audioUrl,
              midadLessonId: active.midadLessonId,
              midadEntryType: active.midadEntryType,
              midadIsRecitation: active.midadIsRecitation,
              positionSeconds: currentSecs,
              totalDurationSeconds: durationSecs,
            );
      }
    });

    if (widget.initialLecture != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _togglePlay(
          widget.initialLecture!,
          seekSeconds: widget.initialSeekSeconds,
        );
      });
    }
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    _playerStateSub?.cancel();
    _lectureSearchCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    try {
      final page = await _fetchPage(1);
      _categories = page.categories;
      _lectures = page.lectures;
      _page = page.page;
      _lastPage = page.lastPage;
    } catch (e, st) {
      // تشخيص مؤقت: الرسالة العامة بالواجهة كانت تخفي السبب الحقيقي (قد
      // يكون خطأ شبكة فعلياً، أو خللاً بتحليل HTML/RSS لا علاقة له
      // بالاتصال) — راجع duroos_repository.dart قبل الشك بالسيرفر البعيد.
      debugPrint(
        'DuroosLecturesScreen[${widget.source.id}, lg=${widget.lg}]: $e',
      );
      debugPrint('$st');
      rethrow;
    }
  }

  Future<DuroosPage> _fetchPage(int page) async {
    switch (widget.source.kind) {
      case DuroosSourceKind.islamweb:
        return _repository.fetchIslamweb(
          widget.source.sid!,
          widget.lg ?? widget.source.initialLg,
          page: page,
        );
      case DuroosSourceKind.rss:
        final lectures = await _repository.fetchRss(widget.source.feedUrl!);
        return DuroosPage(categories: const [], lectures: lectures);
      case DuroosSourceKind.midad:
        final effectiveLg = widget.lg ?? widget.source.initialLg;
        if (effectiveLg == -9901 && widget.source.feedUrl != null) {
          final lectures = await _repository.fetchRss(widget.source.feedUrl!);
          return DuroosPage(categories: const [], lectures: lectures);
        }
        if (effectiveLg != 0) {
          return _repository.fetchMidadCollection(effectiveLg, page: page);
        } else if (widget.source.midadScholarId != null) {
          final midadPage = await _repository.fetchMidadScholar(
            widget.source.midadScholarId!,
            isRecitation: widget.source.midadIsRecitation,
          );
          if (widget.source.feedUrl != null) {
            return DuroosPage(
              categories: [
                const DuroosCategory(
                  lg: -9901,
                  title: 'شرح الإقناع (فقه حنبلي) — بودكاست رسمي',
                ),
                ...midadPage.categories,
              ],
              lectures: midadPage.lectures,
              page: midadPage.page,
              lastPage: midadPage.lastPage,
            );
          }
          return midadPage;
        } else {
          return _repository.fetchMidadSearch(
            widget.source.midadQuery!,
            isRecitation: widget.source.midadIsRecitation,
          );
        }
    }
  }

  bool get _supportsPagination =>
      widget.source.kind == DuroosSourceKind.islamweb ||
      (widget.source.kind == DuroosSourceKind.midad &&
          widget.lg != null &&
          widget.lg != 0 &&
          widget.lg != -9901);

  void _onScroll() {
    if (!_scrollCtrl.hasClients) return;
    final position = _scrollCtrl.position;
    if (position.pixels >= position.maxScrollExtent - 420) {
      _loadMore();
    }
  }

  Future<void> _loadMore() async {
    if (!_supportsPagination || _loadingMore || _moreFailed) return;
    if (_page >= _lastPage) return;
    setState(() => _loadingMore = true);
    try {
      final next = await _fetchPage(_page + 1);
      if (!mounted) return;
      final seen = _lectures.map((l) => l.playbackKey).toSet();
      setState(() {
        _lectures = [
          ..._lectures,
          ...next.lectures.where((l) => seen.add(l.playbackKey)),
        ];
        _page = next.page;
        _lastPage = next.lastPage;
        _loadingMore = false;
      });
    } catch (e) {
      debugPrint(
        'DuroosLecturesScreen[${widget.source.id}]: load more failed: $e',
      );
      if (!mounted) return;
      setState(() {
        _loadingMore = false;
        _moreFailed = true;
      });
    }
  }

  /// نفس شيت `QuranRadioScreen._showSleepTimerSheet` بالضبط (بنية/نصوص)،
  /// لكن يستدعي [duroosSleepTimerProvider] المشترك بدل حالة شاشة محلية —
  /// راجع توثيقه لسبب ذلك.
  void _showSleepTimerSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) {
        final onSurface = Theme.of(sheetCtx).colorScheme.onSurface;
        final active = ref.read(duroosSleepTimerProvider) != null;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.bedtime_outlined, color: themeAccent(sheetCtx)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'مؤقّت النوم للدروس',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'يوقف المحاضرة تلقائياً بعد المدة المحددة لتوفير البطارية والبيانات',
                  style: TextStyle(
                    fontSize: 12,
                    color: onSurface.withValues(alpha: 0.6),
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final m in _kDuroosSleepTimerMinutes)
                      ChoiceChip(
                        label: Text('$m د'),
                        selected: false,
                        onSelected: (_) {
                          ref
                              .read(duroosSleepTimerProvider.notifier)
                              .start(Duration(minutes: m));
                          Navigator.of(sheetCtx).pop();
                        },
                      ),
                  ],
                ),
                if (active) ...[
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: () {
                      ref.read(duroosSleepTimerProvider.notifier).cancel();
                      Navigator.of(sheetCtx).pop();
                    },
                    icon: const Icon(Icons.timer_off_outlined, size: 18),
                    label: const Text('إلغاء المؤقّت الحالي'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFC0392B),
                      side: const BorderSide(color: Color(0xFFC0392B)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _togglePlay(DuroosLecture lecture, {int? seekSeconds}) async {
    final activeNotifier = ref.read(activeDuroosLectureProvider.notifier);
    final active = ref.read(activeDuroosLectureProvider);
    if (active?.playbackKey == lecture.playbackKey &&
        _isPlaying &&
        seekSeconds == null) {
      await _player.pause();
      return;
    }
    final isNewLecture = active?.playbackKey != lecture.playbackKey;
    try {
      _lastCompletedKey = null;
      setState(() => _isLoading = true);
      await ref
          .read(appAudioCoordinatorProvider)
          .prepareForPlayback(AudioCategory.duroos);
      activeNotifier.set(lecture);
      ref.read(activeDuroosScholarProvider.notifier).set(widget.source.title);
      if (isNewLecture) {
        // midad: الرابط المخزَّن بالمحاضرة/التلاوة `null` عمداً (موقّع
        // ومؤقت) — يُجلَب هنا لحظياً قبل التشغيل مباشرة (راجع توثيق
        // `DuroosSourceKind.midad` و`fetchMidadEntryAudio`).
        final audioUrl = widget.source.kind == DuroosSourceKind.midad
            ? await _repository.fetchMidadEntryAudio(
                lecture.midadLessonId!,
                entryType: lecture.midadEntryType,
                isRecitation: lecture.midadIsRecitation,
              )
            : lecture.audioUrl!;
        // CDN إسلام ويب (Azure) يحمي ملفاته من hotlinking — بلا Referer
        // صحيح يرجّع 307 لصفحة الموقع الرئيسية بدل الصوت (تحقّقت بـcurl:
        // 307 بلا الترويسة → 206 audio/mpeg معها). لا ضرر بإرسالها لمصادر
        // rss/midad أيضاً، لكنها غير ضرورية هناك.
        await _player.setUrl(
          audioUrl,
          headers: widget.source.kind == DuroosSourceKind.islamweb
              ? const {'Referer': 'https://audio.islamweb.net/'}
              : null,
        );
      }
      if (seekSeconds != null && seekSeconds > 0) {
        await _player.seek(Duration(seconds: seekSeconds));
      }
      // إشعار نظام فوري (تشغيل/إيقاف/تقديم وترجيع ١٠ث + شريط تقدّم على شاشة القفل)
      // نربط الجلسة فوراً بالمقبض لضمان ظهور الإشعار في لوحة الإشعارات حتى لو غادر المستخدم الشاشة أثناء التحميل
      final audioHandler = ref.read(quranAudioHandlerProvider);
      audioHandler.attachExternalSession(
        _player,
        MediaItem(
          id: 'duroos-${widget.source.id}-${lecture.playbackKey.hashCode}',
          title: lecture.title,
          artist: widget.source.title,
          duration: _player.duration,
        ),
      );
      await _player.play();
    } catch (e) {
      debugPrint(
        'DuroosLecturesScreen[${widget.source.id}]: play failed for ${lecture.playbackKey}: $e',
      );
      if (!mounted) return;
      // فشل التشغيل الكامل: لا نُبقي المحاضرة معلَّمة "قيد التشغيل"
      // بالشريط السفلي (بند ٣-١٢).
      if (ref.read(activeDuroosLectureProvider)?.playbackKey ==
          lecture.playbackKey) {
        activeNotifier.set(null);
      }
      setState(() => _isLoading = false);
      final isNotFound =
          e.toString().contains('404') ||
          e.toString().contains('Response code: 404');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isNotFound
                ? 'عذراً، هذا التسجيل الصوتي غير متوفر على خادم المصدر حالياً'
                : 'تعذّر تشغيل المحاضرة: يرجى التحقق من اتصال الإنترنت',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // حالة مشتركة بين كل شاشات الدروس المفتوحة — راجع duroos_audio_providers.dart.
    final activeLecture = ref.watch(activeDuroosLectureProvider);
    final favorites = ref.watch(duroosFavoritesProvider);
    final history = ref.watch(duroosHistoryProvider);
    final sleepEndsAt = ref.watch(duroosSleepTimerProvider);
    ref.watch(
      duroosSleepTimerTickProvider,
    ); // راجع توثيقه — يفرض تحديث العدّاد كل دقيقة
    final sleepRemainingMinutes = sleepEndsAt == null
        ? null
        : sleepEndsAt.difference(DateTime.now()).inMinutes + 1;

    return Scaffold(
      appBar: GradientAppBar(
        title: widget.title,
        colors: const [AppColors.green, AppColors.greenDeep],
        bottomRadius: 20,
        actions: [
          IconButton(
            tooltip: 'مؤقّت النوم',
            onPressed: () => _showSleepTimerSheet(context, ref),
            icon: sleepRemainingMinutes == null
                ? const Icon(Icons.bedtime_outlined)
                : Badge(
                    label: Text('$sleepRemainingMinutes'),
                    backgroundColor: AppColors.gold,
                    child: const Icon(Icons.bedtime),
                  ),
          ),
        ],
      ),
      body: IslamicPatternBackground(
        child: FutureBuilder<void>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const LoadingState(label: 'جارٍ تحميل الدروس…');
          }
          if (snapshot.hasError) {
            final err = snapshot.error;
            final isParse = err is DuroosParseException;
            final errorText = isParse
                ? err.message
                : 'يرجى التحقق من اتصال الإنترنت والمحاولة مجدداً';

            return ErrorState(
              icon: isParse
                  ? Icons.cloud_off_outlined
                  : Icons.wifi_off_outlined,
              title: 'تعذّر تحميل المحتوى',
              subtitle: errorText,
              onRetry: () => setState(() {
                _categories = const [];
                _lectures = const [];
                _page = 1;
                _lastPage = 1;
                _moreFailed = false;
                _future = _loadInitial();
              }),
            );
          }

          if (_categories.isEmpty && _lectures.isEmpty) {
            return const EmptyState(
              icon: Icons.inbox_outlined,
              message: 'لا يوجد محتوى بهذا القسم حالياً',
            );
          }

          // فلترة ذكية ومطابقة معربة تبحث في التصنيفات والسلاسل والمحاضرات معاً
          final q = _lectureSearchQuery.trim();
          final normQ = normalizeArabicSearch(q);

          final filteredCategories = q.isEmpty
              ? _categories
              : _categories
                    .where(
                      (c) => normalizeArabicSearch(c.title).contains(normQ),
                    )
                    .toList();

          final filteredLectures = q.isEmpty
              ? _lectures
              : _lectures
                    .where(
                      (l) => normalizeArabicSearch(l.title).contains(normQ),
                    )
                    .toList();

          final totalItems = _categories.length + _lectures.length;
          final hasMorePages = _supportsPagination && _page < _lastPage;

          return Column(
            children: [
              // شريط بحث مثبت بالأعلى دائماً وفعّال
              if (totalItems > 1)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
                  child: TextField(
                    controller: _lectureSearchCtrl,
                    onChanged: (v) => setState(() => _lectureSearchQuery = v),
                    decoration: InputDecoration(
                      hintText: 'ابحث في السلاسل والمحاضرات...',
                      hintStyle: TextStyle(
                        fontSize: 12.5,
                        color: onSurface.withValues(alpha: 0.5),
                      ),
                      prefixIcon: Icon(
                        Icons.search,
                        size: 20,
                        color: themeAccent(context),
                      ),
                      suffixIcon: _lectureSearchQuery.isNotEmpty
                          ? IconButton(
                              tooltip: 'مسح البحث',
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: () {
                                _lectureSearchCtrl.clear();
                                setState(() => _lectureSearchQuery = '');
                              },
                            )
                          : null,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      filled: true,
                      fillColor: isDark ? AppColors.surfaceDark : Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: ListView(
                  controller: _scrollCtrl,
                  padding: EdgeInsets.fromLTRB(
                    16,
                    8,
                    16,
                    activeLecture != null
                        ? MediaQuery.paddingOf(context).bottom + 185
                        : 24,
                  ),
                  children: [
                    if (filteredCategories.isNotEmpty ||
                        filteredLectures.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                q.isEmpty
                                    ? 'المحاضرات والسلاسل'
                                    : 'نتائج البحث',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: onSurface.withValues(alpha: 0.75),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${filteredLectures.length}'
                              '${q.isEmpty && hasMorePages ? '+' : ''}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: themeAccent(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (q.isNotEmpty &&
                        filteredLectures.isEmpty &&
                        filteredCategories.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Center(
                          child: Text(
                            'لا توجد سلسلة أو محاضرة مطابقة للبحث',
                            style: TextStyle(
                              color: onSurface.withValues(alpha: 0.6),
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                    for (final category in filteredCategories)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _ListTile(
                          isDark: isDark,
                          onSurface: onSurface,
                          icon: Icons.folder_outlined,
                          title: category.title,
                          subtitle: category.count != null
                              ? '${category.count} محاضرة'
                              : null,
                          trailing: const Icon(Icons.chevron_right, size: 20),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => DuroosLecturesScreen(
                                source: widget.source,
                                title: category.title,
                                lg: category.lg,
                              ),
                            ),
                          ),
                        ),
                      ),
                    for (var i = 0; i < filteredLectures.length; i++) ...[
                      () {
                        final lec = filteredLectures[i];
                        final isFav = favorites.any(
                          (f) => f.id == lec.playbackKey,
                        );
                        final hist = history
                            .where((h) => h.id == lec.playbackKey)
                            .firstOrNull;
                        final progressStr =
                            hist != null && hist.positionSeconds > 10
                            ? 'استمعت حتى ${(hist.positionSeconds ~/ 60).toString().padLeft(2, '0')}:${(hist.positionSeconds % 60).toString().padLeft(2, '0')}'
                            : null;

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _ListTile(
                            isDark: isDark,
                            onSurface: onSurface,
                            icon: Icons.play_circle_outline,
                            title: lec.title,
                            subtitle: progressStr,
                            indexNumber: i + 1,
                            isActive:
                                activeLecture?.playbackKey == lec.playbackKey,
                            isPlaying:
                                activeLecture?.playbackKey == lec.playbackKey &&
                                _isPlaying,
                            isBuffering:
                                activeLecture?.playbackKey == lec.playbackKey &&
                                _isLoading,
                            isFavorite: isFav,
                            onFavoriteTap: () {
                              ref
                                  .read(duroosFavoritesProvider.notifier)
                                  .toggleFavorite(
                                    id: lec.playbackKey,
                                    title: lec.title,
                                    scholarName: widget.source.title,
                                    audioUrl: lec.audioUrl,
                                    midadLessonId: lec.midadLessonId,
                                    midadEntryType: lec.midadEntryType,
                                    midadIsRecitation: lec.midadIsRecitation,
                                  );
                            },
                            onTap: () => _togglePlay(lec),
                          ),
                        );
                      }(),
                    ],
                    // تذييل التحميل التدريجي — يظهر فقط عند وجود صفحات إضافية
                    if (_loadingMore)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: Center(
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      )
                    else if (_moreFailed)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: TextButton.icon(
                          onPressed: () {
                            setState(() => _moreFailed = false);
                            _loadMore();
                          },
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text(
                            'تعذّر تحميل بقية المحاضرات — إعادة المحاولة',
                          ),
                        ),
                      )
                    else if (hasMorePages)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Center(
                          child: Text(
                            'سيتم تحميل بقية المحاضرات أثناء التمرير',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: onSurface.withValues(alpha: 0.35),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
      ),
      bottomSheet: activeLecture == null
          ? null
          : _PlayerBar(
              player: _player,
              lecture: activeLecture,
              isPlaying: _isPlaying,
              isLoading: _isLoading,
              isDark: isDark,
              sourceCredit: switch (widget.source.kind) {
                DuroosSourceKind.islamweb =>
                  'محاضرات وفتاوى صوتية من أرشيف إسلام ويب',
                DuroosSourceKind.rss => 'بودكاست رسمي (روابط صوتية مباشرة)',
                DuroosSourceKind.midad => 'دروس ومحاضرات من موقع مِداد',
              },
              onTogglePlay: () => _togglePlay(activeLecture),
              onClose: () {
                _player.stop();
                ref.read(quranAudioHandlerProvider).detachExternalSession();
                ref.read(activeDuroosLectureProvider.notifier).set(null);
              },
            ),
    );
  }
}

/// شريط المشغّل السفلي العائم لدروس العلم — مزوّد بـ:
/// ١) التحكّم بسرعة التشغيل (1.0x, 1.25x, 1.5x, 1.75x, 2.0x) التي يحتاجها كل طالب علم
/// ٢) التقديم والتأخير ١٠ ثوانٍ
/// ٣) شريط تقدّم سلس بتصميم عصري عائم
class _PlayerBar extends StatefulWidget {
  const _PlayerBar({
    required this.player,
    required this.lecture,
    required this.isPlaying,
    required this.isLoading,
    required this.isDark,
    required this.sourceCredit,
    required this.onTogglePlay,
    required this.onClose,
  });

  final AudioPlayer player;
  final DuroosLecture lecture;
  final bool isPlaying;
  final bool isLoading;
  final bool isDark;
  final String sourceCredit;
  final VoidCallback onTogglePlay;
  final VoidCallback onClose;

  @override
  State<_PlayerBar> createState() => _PlayerBarState();
}

class _PlayerBarState extends State<_PlayerBar> {
  double _speed = 1.0;

  static const List<double> _speeds = [1.0, 1.25, 1.5, 1.75, 2.0];

  void _cycleSpeed() {
    final idx = _speeds.indexOf(_speed);
    final next = _speeds[(idx + 1) % _speeds.length];
    setState(() => _speed = next);
    widget.player.setSpeed(next);
  }

  void _seekRelative(int seconds) {
    final pos = widget.player.position;
    final target = pos + Duration(seconds: seconds);
    widget.player.seek(target < Duration.zero ? Duration.zero : target);
  }

  static String _format(Duration d) {
    if (d.isNegative) d = Duration.zero;
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
      decoration: BoxDecoration(
        color: AppCard.surface(context),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: widget.isDark ? 0.45 : 0.16),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
        border: Border.all(
          color: (widget.isDark
              ? AppColors.lineDark
              : AppColors.gold.withValues(alpha: 0.35)),
          width: 1.2,
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // شريط التقديم والتأخير والوقت
            StreamBuilder<Duration?>(
              stream: widget.player.durationStream,
              builder: (context, durationSnap) {
                final duration = durationSnap.data ?? Duration.zero;
                return StreamBuilder<Duration>(
                  stream: widget.player.positionStream,
                  builder: (context, positionSnap) {
                    var position = positionSnap.data ?? Duration.zero;
                    if (duration > Duration.zero && position > duration) {
                      position = duration;
                    }
                    final maxMs = duration.inMilliseconds > 0
                        ? duration.inMilliseconds.toDouble()
                        : 1.0;

                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 3,
                            thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 6,
                            ),
                            overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 12,
                            ),
                            activeTrackColor: themeAccent(context),
                            inactiveTrackColor:
                                (widget.isDark ? Colors.white : Colors.black)
                                    .withValues(alpha: 0.12),
                            thumbColor: themeAccent(context),
                          ),
                          child: Slider(
                            min: 0,
                            max: maxMs,
                            value: position.inMilliseconds.toDouble().clamp(
                              0,
                              maxMs,
                            ),
                            onChanged: duration > Duration.zero
                                ? (v) => widget.player.seek(
                                    Duration(milliseconds: v.round()),
                                  )
                                : null,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                _format(position),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.bold,
                                  color: onSurface.withValues(alpha: 0.6),
                                ),
                              ),
                              Text(
                                duration > Duration.zero
                                    ? '-${_format(duration - position)}'
                                    : '--:--',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.bold,
                                  color: onSurface.withValues(alpha: 0.6),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            ),

            // عنوان المحاضرة
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.lecture.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    tooltip: 'إغلاق المشغل',
                    onPressed: widget.onClose,
                  ),
                ],
              ),
            ),

            // أزرار التحكم الكاملة (سرعة التشغيل + تقديم/تأخير ١٠ث + تشغيل/إيقاف)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                // زر سرعة التشغيل
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: _cycleSpeed,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: themeAccent(context).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${_speed}x',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: themeAccent(context),
                      ),
                    ),
                  ),
                ),

                // تأخير ١٠ ثوانٍ
                IconButton.filledTonal(
                  tooltip: 'تأخير ١٠ ثوانٍ',
                  style: IconButton.styleFrom(
                    shape: const CircleBorder(),
                    backgroundColor: themeAccent(context).withValues(alpha: 0.12),
                  ),
                  icon: Icon(
                    Icons.replay_10_rounded,
                    size: 22,
                    color: themeAccent(context),
                  ),
                  onPressed: () => _seekRelative(-10),
                ),

                // زر التشغيل/الإيقاف الرئيسي
                IconButton.filled(
                  tooltip: widget.isPlaying ? 'إيقاف مؤقت' : 'تشغيل',
                  style: IconButton.styleFrom(
                    backgroundColor: themeAccent(context),
                    padding: const EdgeInsets.all(10),
                  ),
                  icon: widget.isLoading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : Icon(
                          widget.isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 26,
                        ),
                  onPressed: widget.onTogglePlay,
                ),

                // تقديم ١٠ ثوانٍ
                IconButton.filledTonal(
                  tooltip: 'تقديم ١٠ ثوانٍ',
                  style: IconButton.styleFrom(
                    shape: const CircleBorder(),
                    backgroundColor: themeAccent(context).withValues(alpha: 0.12),
                  ),
                  icon: Icon(
                    Icons.forward_10_rounded,
                    size: 22,
                    color: themeAccent(context),
                  ),
                  onPressed: () => _seekRelative(10),
                ),
              ],
            ),

            // حقوق ومصدر المادة العلمية
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.public,
                    size: 10.5,
                    color: onSurface.withValues(alpha: 0.45),
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      widget.sourceCredit,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: onSurface.withValues(alpha: 0.52),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ListTile extends StatelessWidget {
  const _ListTile({
    required this.isDark,
    required this.onSurface,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.indexNumber,
    this.isActive = false,
    this.isPlaying = false,
    this.isBuffering = false,
    this.isFavorite = false,
    this.onFavoriteTap,
    required this.onTap,
  });

  final bool isDark;
  final Color onSurface;
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final int? indexNumber;
  final bool isActive;
  final bool isPlaying;
  final bool isBuffering;
  final bool isFavorite;
  final VoidCallback? onFavoriteTap;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = themeAccent(context);

    return Material(
      color: isActive
          ? accent.withValues(alpha: isDark ? 0.18 : 0.08)
          : (isDark ? AppColors.surfaceDark : Colors.white),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: isActive
                ? Border.all(color: accent.withValues(alpha: 0.55), width: 1.2)
                : null,
          ),
          child: Row(
            children: [
              // رقم الدرس أو أيقونة التصنيف
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isActive
                      ? accent
                      : accent.withValues(alpha: isDark ? 0.2 : 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: indexNumber != null
                    ? Text(
                        '$indexNumber',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: isActive ? Colors.white : accent,
                        ),
                      )
                    : Icon(
                        icon,
                        color: isActive ? Colors.white : accent,
                        size: 18,
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: isActive
                            ? FontWeight.w800
                            : FontWeight.w600,
                        fontSize: 13,
                        height: 1.3,
                        color: isActive ? accent : onSurface,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle!,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: onSurface.withValues(alpha: 0.45),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (onFavoriteTap != null)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  iconSize: 21,
                  tooltip: isFavorite
                      ? 'إزالة من المفضلة'
                      : 'إضافة إلى المفضلة',
                  icon: Icon(
                    isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
                    color: isFavorite
                        ? const Color(0xFFD4AF67)
                        : onSurface.withValues(alpha: 0.35),
                  ),
                  onPressed: onFavoriteTap,
                ),
              if (isBuffering)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else if (trailing != null)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 4),
                  child: IconTheme(
                    data: IconThemeData(
                      color: onSurface.withValues(alpha: 0.4),
                    ),
                    child: trailing!,
                  ),
                )
              else
                IconButton.filledTonal(
                  tooltip: isPlaying ? 'إيقاف مؤقت' : 'تشغيل',
                  style: IconButton.styleFrom(
                    backgroundColor: isActive
                        ? accent
                        : accent.withValues(alpha: isDark ? 0.2 : 0.1),
                    foregroundColor: isActive ? Colors.white : accent,
                  ),
                  iconSize: 20,
                  icon: Icon(
                    isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  ),
                  onPressed: onTap,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
