import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/audio/quran_audio_controller.dart';
import '../../features/duroos/duroos_audio_providers.dart';
import '../../features/radio/radio_audio_providers.dart';

/// يحدد ما إذا كان أي مشغل صوتي عائم نشطاً في التطبيق
/// (سواء راديو، دروس، أو تلاوة قرآن).
final isGlobalAudioActiveProvider = Provider<bool>((ref) {
  final hasRadio = ref.watch(activeRadioStationProvider) != null;
  final hasDuroos = ref.watch(activeDuroosLectureProvider) != null;
  final quranActive = ref.watch(quranAudioControllerProvider).isActive;
  return hasRadio || hasDuroos || quranActive;
});

/// مزود الحشوة السفلية الديناميكية الموحد لكافة الشاشات والقوائم.
/// يضمن عدم حجب شريط التنقل السفلي العائم (Floating Dock) أو المشغل المصغر (Mini Player)
/// لأي بطاقة أو زر أو عنصر في أسفل القائمة.
final bottomDockPaddingProvider = Provider<double>((ref) {
  final isAudioActive = ref.watch(isGlobalAudioActiveProvider);
  // الارتفاع الأساسي لشريط التنقل العائم مع هوامشه (حوالي 70dp) + هامش أمان (25dp) = 95dp.
  // وعند نشاط المشغل الصوتي المصغر يضاف ارتفاعه (~65dp) = 160dp.
  return 95.0 + (isAudioActive ? 65.0 : 0.0);
});
