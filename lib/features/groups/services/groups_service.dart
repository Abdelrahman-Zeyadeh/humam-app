import 'dart:convert' show base64Encode;
import 'dart:io' show File;
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/faith_group.dart';
import 'social_safety_service.dart';

/// يُرمى داخل معاملة حجز الرمز فقط عند تصادمه — يُلتقط محلياً لإعادة
/// المحاولة برمز آخر (لا يصل للمستخدم أبداً).
class _GroupCodeTaken implements Exception {
  const _GroupCodeTaken();
}

class GroupsService {
  static final GroupsService instance = GroupsService._();
  GroupsService._();

  FirebaseFirestore get _firestore => FirebaseFirestore.instance;
  FirebaseAuth? get _auth {
    try {
      return FirebaseAuth.instance;
    } catch (_) {
      return null;
    }
  }

  static const String _kSavedGroupIdsKey = 'faith_groups_saved_ids';

  /// أكواد المجموعات المحفوظة محلياً (بنفس ترتيب `_kSavedGroupIdsKey` غير
  /// مضمون) — تلزم لاستعادة العضويات على جهاز جديد عبر المزامنة السحابية
  /// (لا يمكن قراءة كود مجموعة لسنا أعضاء بها؛ القواعد تمنع `get` لغير
  /// العضو)، فنخزّنه محلياً وقت الإنشاء/الانضمام ونرفعه سحابياً.
  static const String _kSavedGroupCodesKey = 'faith_groups_saved_codes';
  static const String _kMyAvatarIndexKey = 'faith_groups_my_avatar_index';
  static const String _kHideDetailsKey = 'faith_groups_hide_details';

  Future<bool> getHideDetailedBreakdown() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_kHideDetailsKey) ?? false;
  }

  Future<void> setHideDetailedBreakdown(bool hide) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kHideDetailsKey, hide);
  }

  /// الأفاتار المختار شخصياً (راجع `group_avatars.dart`) — تفضيل بسيط
  /// بمستوى الجهاز لا الحساب، محفوظ محلياً فقط (`SharedPreferences`، نفس
  /// فلسفة تعليق `sharedPreferencesProvider`: "للإعدادات البسيطة فقط") —
  /// لا داعي لعمود/جدول drift جديد لقيمة تجميلية بحتة. يُستخدَم بكل مجموعة
  /// ينشئها/ينضمّ لها المستخدم، لا أفاتار مستقل لكل مجموعة.
  Future<int> getMyAvatarIndex() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_kMyAvatarIndexKey) ?? 0;
  }

  Future<void> setMyAvatarIndex(int index) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kMyAvatarIndexKey, index);
  }

  /// يحوّل مسار الصورة الشخصية المحلية إلى Base64 مضغوط لمشاركتها في
  /// بطاقات أعضاء المجموعة (بحد أقصى ~45 كيلوبايت).
  ///
  /// الصورة المحلية أصلها 512px (راجع `edit_profile_dialog.dart`)، وترميزها
  /// كما هي يتجاوز الحد غالباً فيُسقَط الأفاتار بصمت. هنا نصغّرها إلى 256px
  /// ونضغطها JPEG تدريجياً حتى تنزل تحت الحد — الأفاتار يُعرَض بحجم ~40px
  /// فـ256px أكثر من كافية.
  static Future<String?> encodeAvatarBase64(String avatarPath) async {
    final path = avatarPath.trim();
    if (path.isEmpty) return null;
    const maxBytes = 45000;
    try {
      final file = File(path);
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) return null;

      List<int>? encoded;
      final decoded = img.decodeImage(bytes);
      if (decoded != null) {
        final resized = (decoded.width > 256 || decoded.height > 256)
            ? img.copyResize(
                decoded,
                width: decoded.width >= decoded.height ? 256 : null,
                height: decoded.height > decoded.width ? 256 : null,
              )
            : decoded;
        for (final quality in [80, 65, 50, 35]) {
          final jpg = img.encodeJpg(resized, quality: quality);
          if (jpg.length <= maxBytes) {
            encoded = jpg;
            break;
          }
        }
        // صورة معقّدة لدرجة تجاوزت الحد حتى بأدنى جودة — صغّر أكثر مرة أخيرة.
        if (encoded == null) {
          final smaller = img.copyResize(
            resized,
            width: resized.width >= resized.height ? 128 : null,
            height: resized.height > resized.width ? 128 : null,
          );
          final jpg = img.encodeJpg(smaller, quality: 60);
          if (jpg.length <= maxBytes) encoded = jpg;
        }
      }

      // لم نستطع فكّ الترميز (صيغة غريبة) — نرسل الأصل فقط إن كان صغيراً.
      encoded ??= bytes.length <= maxBytes ? bytes : null;
      if (encoded == null) return null;
      return base64Encode(encoded);
    } catch (_) {
      return null;
    }
  }

  /// التأكد من تسجيل الدخول المجهول وحيازة معرّف مستخدم فريد
  Future<User?> ensureAuthenticated() async {
    try {
      final auth = _auth;
      if (auth == null) return null;
      if (auth.currentUser != null) {
        return auth.currentUser;
      }
      final cred = await auth.signInAnonymously();
      return cred.user;
    } catch (e) {
      debugPrint('GroupsService.ensureAuthenticated error: $e');
      return null;
    }
  }

  String? get currentUserId {
    try {
      return _auth?.currentUser?.uid;
    } catch (_) {
      return null;
    }
  }

  /// قائمة معرفات المجموعات التي انضم إليها المستخدم محلياً
  Future<List<String>> getMyGroupIds() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_kSavedGroupIdsKey) ?? [];
  }

  /// أكواد المجموعات المحفوظة محلياً (لاستعادة العضويات سحابياً).
  Future<List<String>> getMyGroupCodes() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_kSavedGroupCodesKey) ?? [];
  }

  /// استعادة العضويات من أكواد وصلت بالمزامنة السحابية (جهاز جديد): ينضمّ
  /// لكل كود ليس محفوظاً لدينا أصلاً. فشل كود واحد (مجموعة محذوفة/كود قديم)
  /// لا يوقف البقية.
  Future<void> rejoinGroupsByCodes(
    List<String> codes, {
    required String displayName,
    required int avatarIndex,
  }) async {
    if (codes.isEmpty) return;
    for (final code in codes) {
      final cleanCode = code.trim().toUpperCase();
      if (!RegExp(r'^[A-Z0-9]{6}$').hasMatch(cleanCode)) continue;
      try {
        await joinGroupByCode(
          code: cleanCode,
          displayName: displayName,
          avatarIndex: avatarIndex,
          initialProgress: const DailyDeedsProgress(),
        );
      } catch (e) {
        debugPrint('rejoinGroupsByCodes ($cleanCode) failed: $e');
      }
    }
  }

  Future<void> _saveGroupIdLocally(String groupId, {String? code}) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_kSavedGroupIdsKey) ?? [];
    if (!list.contains(groupId)) {
      list.add(groupId);
      await prefs.setStringList(_kSavedGroupIdsKey, list);
    }
    if (code != null && code.isNotEmpty) {
      final codes = prefs.getStringList(_kSavedGroupCodesKey) ?? [];
      if (!codes.contains(code)) {
        codes.add(code);
        await prefs.setStringList(_kSavedGroupCodesKey, codes);
      }
    }
  }

  Future<void> _removeGroupIdLocally(String groupId) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_kSavedGroupIdsKey) ?? [];
    list.remove(groupId);
    await prefs.setStringList(_kSavedGroupIdsKey, list);
  }

  /// يحذف كود مجموعة غادرها المستخدم — بدونه كانت العضوية **تعود حية**
  /// عند أول استعادة سحابية (`rejoinGroupsByCodes`) لأن الأكواد تبقى محفوظة.
  Future<void> _removeGroupCodeLocally(String code) async {
    final prefs = await SharedPreferences.getInstance();
    final codes = prefs.getStringList(_kSavedGroupCodesKey) ?? [];
    if (codes.remove(code)) {
      await prefs.setStringList(_kSavedGroupCodesKey, codes);
    }
  }

  /// يُفرغ كاش **معرّفات** العضويات المحلي دون المساس بالأكواد — يُستدعى عند
  /// تسجيل الخروج من حساب حقيقي (بند ٥-١): الجلسة المجهولة الجديدة التي
  /// ستنشأ لاحقاً تحمل uid مختلفاً، فعرض مجموعات العضوية القديمة عليها يعني
  /// بطاقات مكسورة وفشل صلاحيات. الأكواد تبقى كي تُستعاد العضويات فعلياً عند
  /// الدخول من جديد (`_applyCloudData` → `rejoinGroupsByCodes`).
  Future<void> clearLocalMembershipCache() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kSavedGroupIdsKey);
  }

  static const String _kGroupCodeChars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  /// إنشاء مجموعة جديدة — **معاملة ذرّية واحدة**: حجز رمز فريد في
  /// `group_codes/{code}` (معرّف الوثيقة = الرمز نفسه، فالتصادم محال،
  /// والتفرد مضمون بأمان) + كتابة وثيقة المجموعة + عضوية المنشئ. لا توجد
  /// مجموعة بلا رمز ولا رمز بلا مجموعة.
  ///
  /// كان سابقاً `where('code', isEqualTo:)` يتطلب `list` على المجموعة —
  /// وهو ما كان يسرب رموز كل المجموعات لأي موثّق. الآن `list` مغلق بقواعد
  /// الأمان، والتحقق من التفرد عبر `get` على وثيقة الرمز مباشرة.
  Future<FaithGroup> createGroup({
    required String name,
    required String description,
    required String creatorName,
    String emoji = '',
    required int avatarIndex,
    String? photoBase64,
    required DailyDeedsProgress initialProgress,
    int streak = 0,
  }) async {
    final user = await ensureAuthenticated();
    if (user == null) {
      throw Exception('تعذّر الاتصال بالخدمة. تأكد من اتصال الإنترنت.');
    }

    final groupRef = _firestore.collection('groups').doc();
    final member = GroupMember(
      userId: user.uid,
      displayName:
          creatorName.trim().isEmpty ? 'صاحب همّة' : creatorName.trim(),
      avatarIndex: avatarIndex,
      photoBase64: photoBase64,
      currentStreak: streak,
      progress: initialProgress,
      lastUpdated: DateTime.now(),
    );

    final rnd = Random.secure();
    FaithGroup? created;
    for (var attempt = 0; attempt < 8 && created == null; attempt++) {
      final candidate = List.generate(
        6,
        (_) => _kGroupCodeChars[rnd.nextInt(_kGroupCodeChars.length)],
      ).join();
      final codeRef = _firestore.collection('group_codes').doc(candidate);
      try {
        await _firestore.runTransaction((tx) async {
          final snap = await tx.get(codeRef);
          if (snap.exists) throw const _GroupCodeTaken();
          final group = FaithGroup(
            id: groupRef.id,
            name: name.trim(),
            code: candidate,
            creatorId: user.uid,
            description: description.trim(),
            emoji: emoji,
            membersCount: 1,
            createdAt: DateTime.now(),
          );
          tx.set(groupRef, group.toMap());
          tx.set(codeRef, {
            'groupId': groupRef.id,
            'createdAt': FieldValue.serverTimestamp(),
          });
          tx.set(groupRef.collection('members').doc(user.uid), member.toMap());
          created = group;
        });
      } on _GroupCodeTaken {
        continue; // تصادم نادر — جرّب رمزاً آخر
      }
    }

    final result = created;
    if (result == null) {
      throw Exception('تعذّر توليد رمز فريد، حاول مجدداً.');
    }
    await _saveGroupIdLocally(groupRef.id, code: result.code);
    return result;
  }

  /// الانضمام إلى مجموعة بواسطة رمز الدعوة المكون من ٦ أحرف/أرقام مع معاملة ذرّية
  Future<FaithGroup> joinGroupByCode({
    required String code,
    required String displayName,
    required int avatarIndex,
    String? photoBase64,
    required DailyDeedsProgress initialProgress,
    int streak = 0,
  }) async {
    final user = await ensureAuthenticated();
    if (user == null) {
      throw Exception('تعذّر الاتصال بالخدمة. تأكد من اتصال الإنترنت.');
    }

    final cleanCode = code.trim().toUpperCase();
    // البحث عن معرّف المجموعة عبر وثيقة الرمز المفردة (`group_codes/{code}`)
    // — `get` فقط بمعرفة الرمز الدقيق، بدل استعلام `where('code')` الذي
    // كان يتطلب `list` على كل المجموعات (ثغرة تسريب الرموز).
    final codeSnap =
        await _firestore.collection('group_codes').doc(cleanCode).get();
    final groupId = (codeSnap.data()?['groupId'] as String?) ?? '';
    if (!codeSnap.exists || groupId.isEmpty) {
      throw Exception('رمز المجموعة غير صحيح أو المجموعة غير موجودة.');
    }

    final groupRef = _firestore.collection('groups').doc(groupId);
    final memberRef = groupRef.collection('members').doc(user.uid);

    final group = await _firestore.runTransaction((transaction) async {
      final groupSnap = await transaction.get(groupRef);
      if (!groupSnap.exists) {
        throw Exception('المجموعة لم تعد موجودة.');
      }
      final currentMembersCount =
          (groupSnap.data()?['membersCount'] as num?)?.toInt() ?? 0;
      final memberSnap = await transaction.get(memberRef);
      final isNew = !memberSnap.exists;

      final member = GroupMember(
        userId: user.uid,
        displayName:
            displayName.trim().isEmpty ? 'صاحب همّة' : displayName.trim(),
        avatarIndex: avatarIndex,
        photoBase64: photoBase64,
        currentStreak: streak,
        progress: initialProgress,
        lastUpdated: DateTime.now(),
      );

      final memberMap = member.toMap();
      // عند إعادة الانضمام (استعادة سحابية بجهاز جديد) قد لا تكون الصورة
      // جاهزة بعد — لا نمحو صورة محفوظة سحابياً لمجرد أن الجهاز لم يُرسلها.
      if (photoBase64 == null) memberMap.remove('photoBase64');
      transaction.set(memberRef, memberMap, SetOptions(merge: true));
      if (isNew) {
        transaction.update(groupRef, {'membersCount': currentMembersCount + 1});
      }

      return FaithGroup.fromFirestore(groupSnap);
    });

    await _saveGroupIdLocally(group.id, code: cleanCode);
    return group;
  }

  /// مغادرة المجموعة بضمان قراءة العضو أولاً وتفادي إنقاص العداد إن لم يكن موجوداً
  Future<void> leaveGroup(String groupId) async {
    final user = _auth?.currentUser;
    if (user == null) {
      await _removeGroupIdLocally(groupId);
      return;
    }

    String? leftCode;
    try {
      final groupRef = _firestore.collection('groups').doc(groupId);
      final memberRef = groupRef.collection('members').doc(user.uid);

      await _firestore.runTransaction((transaction) async {
        final memberDoc = await transaction.get(memberRef);
        if (!memberDoc.exists) {
          return;
        }
        final groupDoc = await transaction.get(groupRef);
        transaction.delete(memberRef);
        if (groupDoc.exists) {
          leftCode = groupDoc.data()?['code'] as String?;
          final count =
              (groupDoc.data()?['membersCount'] as num?)?.toInt() ?? 1;
          transaction.update(groupRef, {'membersCount': max(0, count - 1)});
        }
      });
    } catch (e) {
      debugPrint('leaveGroup remote error: $e');
    }

    await _removeGroupIdLocally(groupId);
    // الكود يُحذف أيضاً وإلا عادت العضوية عند أول استعادة سحابية بالأكواد
    if (leftCode != null && leftCode!.isNotEmpty) {
      await _removeGroupCodeLocally(leftCode!);
    }
  }

  /// **تطهير بيانات المستخدم من كل المجموعات** — يُستدعى من تدفّق حذف
  /// الحساب (`CloudSyncController.deleteAccount`): يغادر كل مجموعة يحفظ
  /// معرّفها محلياً (حذف العضوية + إنقاص العدّاد بمعاملة)، ويحذف نكزاته
  /// المرسَلة. فشل مجموعة واحدة لا يوقف البقية (أفضل جهد). القواعد تسمح
  /// بحذف النكزات الذاتية وللعضوية.
  Future<void> purgeMyGroupData() async {
    final uid = _auth?.currentUser?.uid;
    if (uid == null) return;
    final ids = await getMyGroupIds();
    for (final groupId in ids) {
      try {
        final nudges = await _firestore
            .collection('groups')
            .doc(groupId)
            .collection('nudges')
            .where('fromUserId', isEqualTo: uid)
            .limit(300)
            .get();
        for (final d in nudges.docs) {
          try {
            await d.reference.delete();
          } catch (_) {}
        }
      } catch (e) {
        debugPrint('purgeMyGroupData nudges ($groupId): $e');
      }
      await leaveGroup(groupId);
    }
  }

  /// مزامنة تقدّم أعمال اليوم والليلة في المجموعة
  Future<void> syncMyProgress({
    required String groupId,
    required DailyDeedsProgress progress,
    required String displayName,
    required int avatarIndex,
    String? photoBase64,
    bool? hideDetailedBreakdown,
    required int streak,
  }) async {
    final user = _auth?.currentUser;
    if (user == null) return;

    final validation = ProgressValidator.validateDailyProgress(progress);
    if (!validation.isValid) {
      debugPrint(
        'syncMyProgress rejected invalid progress: ${validation.error}',
      );
      return;
    }

    try {
      final memberRef = _firestore
          .collection('groups')
          .doc(groupId)
          .collection('members')
          .doc(user.uid);
      final hideDetails =
          hideDetailedBreakdown ?? await getHideDetailedBreakdown();

      final member = GroupMember(
        userId: user.uid,
        displayName: displayName,
        avatarIndex: avatarIndex,
        photoBase64: photoBase64,
        hideDetailedBreakdown: hideDetails,
        currentStreak: streak,
        progress: progress,
        lastUpdated: DateTime.now(),
      );

      await memberRef.set(member.toMap(), SetOptions(merge: true));
    } catch (e) {
      debugPrint('syncMyProgress error: $e');
    }
  }

  /// إرسال نكزة أو تذكير إيماني لعضو في المجموعة
  Future<void> sendNudge({
    required String groupId,
    required String toUserId,
    required String toUserName,
    required String fromUserName,
    required String message,
    required String type,
    int? scheduledHour,
    int? scheduledMinute,
  }) async {
    final user = await ensureAuthenticated();
    if (user == null) return;

    final nudgeRef =
        _firestore.collection('groups').doc(groupId).collection('nudges').doc();

    final nudge = GroupNudge(
      id: nudgeRef.id,
      fromUserId: user.uid,
      fromUserName: fromUserName,
      toUserId: toUserId,
      toUserName: toUserName,
      type: type,
      message: message,
      sentAt: DateTime.now(),
      scheduledHour: scheduledHour,
      scheduledMinute: scheduledMinute,
    );

    await nudgeRef.set(nudge.toMap());
  }

  /// إرسال تذكير/إشعار جماعي لعضو أو عدة أعضاء أو كامل المجموعة عبر دفعة ذرية
  Future<int> sendGroupNotification({
    required String groupId,
    required List<GroupMember> recipients,
    required String fromUserName,
    required String message,
    required String type,
    int? scheduledHour,
    int? scheduledMinute,
  }) async {
    final user = await ensureAuthenticated();
    if (user == null || recipients.isEmpty) return 0;

    final batch = _firestore.batch();
    final now = DateTime.now();
    final nudgesCol =
        _firestore.collection('groups').doc(groupId).collection('nudges');

    var count = 0;
    for (final m in recipients) {
      final docRef = nudgesCol.doc();
      final nudge = GroupNudge(
        id: docRef.id,
        fromUserId: user.uid,
        fromUserName: fromUserName,
        toUserId: m.userId,
        toUserName: m.displayName,
        type: type,
        message: message,
        sentAt: now,
        scheduledHour: scheduledHour,
        scheduledMinute: scheduledMinute,
      );
      batch.set(docRef, nudge.toMap());
      count++;
    }
    if (count > 0) {
      await batch.commit();
    }
    return count;
  }

  /// الاستماع المباشر لبيانات المجموعة
  Stream<FaithGroup?> streamGroup(String groupId) {
    return _firestore.collection('groups').doc(groupId).snapshots().map((doc) {
      if (!doc.exists) return null;
      return FaithGroup.fromFirestore(doc);
    });
  }

  /// الاستماع المباشر لأعضاء المجموعة مرتبين حسب نسبة إنجاز اليوم تنازلياً
  Stream<List<GroupMember>> streamMembers(String groupId) {
    return _firestore
        .collection('groups')
        .doc(groupId)
        .collection('members')
        .orderBy('scorePercentage', descending: true)
        .snapshots()
        .map(
          (snap) =>
              snap.docs.map((doc) => GroupMember.fromFirestore(doc)).toList(),
        );
  }

  /// إنشاء تحدٍ جماعي جديد بموعد نهائي — أي عضو يقدر ينشئ (لا حصر بمنشئ
  /// المجموعة). لا نمنع إنشاء تحدٍ ثانٍ أثناء وجود تحدٍ نشط أصلاً هون
  /// عمداً (تعقيد تحقّق إضافي بمعاملة/استعلام مسبق لقيمة محدودة) —
  /// `streamActiveChallenges` تعرض الأحدث فقط بالواجهة، والقديم يبقى
  /// بالسجل التاريخي.
  Future<GroupChallenge> createChallenge({
    required String groupId,
    required String title,
    required String unit,
    required int targetValue,
    required DateTime startDate,
    required DateTime endDate,
    required String creatorName,
    int? surahNumber,
    int? surahStartPage,
  }) async {
    final user = await ensureAuthenticated();
    if (user == null) {
      throw Exception('تعذّر الاتصال بالخدمة. تأكد من اتصال الإنترنت.');
    }

    final ref = _firestore
        .collection('groups')
        .doc(groupId)
        .collection('challenges')
        .doc();
    final challenge = GroupChallenge(
      id: ref.id,
      title: title.trim(),
      unit: unit.trim().isEmpty ? 'نقطة' : unit.trim(),
      targetValue: targetValue,
      createdBy: user.uid,
      createdByName:
          creatorName.trim().isEmpty ? 'صاحب همّة' : creatorName.trim(),
      startDate: startDate,
      endDate: endDate,
      createdAt: DateTime.now(),
      surahNumber: surahNumber,
      surahStartPage: surahStartPage,
    );
    await ref.set(challenge.toMap());
    return challenge;
  }

  /// إضافة تقدّم لعضو بتحدٍ معيّن — تجميعي (`FieldValue.increment`) لا
  /// استبدال، فأكثر من رفعة بنفس الجلسة تتراكم بلا فقدان قيمة سابقة.
  Future<void> contributeToChallenge({
    required String groupId,
    required String challengeId,
    required int addValue,
    required String displayName,
    required int avatarIndex,
  }) async {
    final user = await ensureAuthenticated();
    if (user == null || addValue <= 0) return;

    final validation = ProgressValidator.validateChallengeContribution(
      unit: '',
      addValue: addValue,
    );
    if (!validation.isValid) {
      debugPrint('contributeToChallenge rejected: ${validation.error}');
      return;
    }

    try {
      final progressRef = _firestore
          .collection('groups')
          .doc(groupId)
          .collection('challenges')
          .doc(challengeId)
          .collection('progress')
          .doc(user.uid);

      await progressRef.set({
        'userId': user.uid,
        'displayName': displayName,
        'avatarIndex': avatarIndex,
        'value': FieldValue.increment(addValue),
        'updatedAt': Timestamp.fromDate(DateTime.now()),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('contributeToChallenge error: $e');
    }
  }

  /// أرشفة تحدٍ منتهٍ — منشئ التحدي فقط (راجع قاعدة الأمان بـ`firestore.rules`).
  Future<void> archiveChallenge({
    required String groupId,
    required String challengeId,
  }) async {
    await _firestore
        .collection('groups')
        .doc(groupId)
        .collection('challenges')
        .doc(challengeId)
        .update({'archived': true});
  }

  /// الاستماع المباشر لأحدث تحدٍ غير مؤرشَف (النشط حالياً إن وُجد).
  Stream<GroupChallenge?> streamActiveChallenge(String groupId) {
    return _firestore
        .collection('groups')
        .doc(groupId)
        .collection('challenges')
        .where('archived', isEqualTo: false)
        .orderBy('createdAt', descending: true)
        .limit(1)
        .snapshots()
        .map(
          (snap) => snap.docs.isEmpty
              ? null
              : GroupChallenge.fromFirestore(snap.docs.first),
        );
  }

  /// سجل التحديات المؤرشَفة (السابقة) بالمجموعة، الأحدث أولاً.
  Stream<List<GroupChallenge>> streamChallengeHistory(String groupId) {
    return _firestore
        .collection('groups')
        .doc(groupId)
        .collection('challenges')
        .where('archived', isEqualTo: true)
        .orderBy('endDate', descending: true)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((doc) => GroupChallenge.fromFirestore(doc))
              .toList(),
        );
  }

  /// الاستماع المباشر لتقدّم أعضاء تحدٍ معيّن، مرتَّب تنازلياً حسب القيمة.
  Stream<List<ChallengeProgress>> streamChallengeProgress({
    required String groupId,
    required String challengeId,
  }) {
    return _firestore
        .collection('groups')
        .doc(groupId)
        .collection('challenges')
        .doc(challengeId)
        .collection('progress')
        .orderBy('value', descending: true)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((doc) => ChallengeProgress.fromFirestore(doc))
              .toList(),
        );
  }

  /// الاستماع المباشر لآخر رسائل التشجيع في المجموعة (حتى 50 رسالة)
  Stream<List<GroupNudge>> streamNudges(String groupId) {
    return _firestore
        .collection('groups')
        .doc(groupId)
        .collection('nudges')
        .orderBy('sentAt', descending: true)
        .limit(50)
        .snapshots()
        .map(
          (snap) =>
              snap.docs.map((doc) => GroupNudge.fromFirestore(doc)).toList(),
        );
  }

  String _nudgesClearedKey(String groupId) => 'groups_nudges_cleared_at_$groupId';

  /// وقت آخر تنظيف محلي لسجل التواصي لهذه المجموعة (يضمن تنظيف العرض فوراً
  /// حتى إن منعت قواعد Firestore حذف رسائل الأعضاء الآخرين).
  Future<DateTime?> getNudgesClearedAt(String groupId) async {
    final prefs = await SharedPreferences.getInstance();
    final ms = prefs.getInt(_nudgesClearedKey(groupId));
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  /// حذف رسالة تواصل واحدة (من السيرفر للمُرسِل أو إخفائها محلياً عند عدم الصلاحية).
  Future<bool> deleteNudge({
    required String groupId,
    required String nudgeId,
  }) async {
    try {
      await _firestore
          .collection('groups')
          .doc(groupId)
          .collection('nudges')
          .doc(nudgeId)
          .delete();
      return true;
    } catch (e) {
      debugPrint('deleteNudge error: $e');
      return false;
    }
  }

  /// تنظيف سجل رسائل التواصي: يحذف من Firestore كل الرسائل المسموح بحذفها
  /// ويحفظ علامة تنظيف محلية لإخفاء الرسائل الأقدم فوراً على هذا الجهاز.
  Future<int> clearGroupNudges({
    required String groupId,
    required List<GroupNudge> nudges,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
      _nudgesClearedKey(groupId),
      DateTime.now().millisecondsSinceEpoch,
    );

    final uid = currentUserId;
    if (uid == null || nudges.isEmpty) return 0;

    final col = _firestore.collection('groups').doc(groupId).collection('nudges');
    var deletedCount = 0;
    final batch = _firestore.batch();
    var ops = 0;
    for (final n in nudges) {
      if (n.fromUserId == uid || n.toUserId == uid) {
        batch.delete(col.doc(n.id));
        ops++;
      }
    }
    if (ops > 0) {
      try {
        await batch.commit();
        deletedCount = ops;
      } catch (e) {
        // لو رفضت قواعد السيرفر دفعة واحدة (مثلاً رسالة لعضو آخر)، نكتفي بالتنظيف المحلي
        debugPrint('clearGroupNudges batch skipped: $e');
      }
    }
    return deletedCount;
  }
}
