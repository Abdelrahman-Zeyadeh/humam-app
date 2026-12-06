import 'dart:async' show unawaited;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'adhan_notification_service.dart';
import 'notification_history_service.dart';

/// معالج رسائل Firebase Cloud Messaging بالخلفية/التطبيق المغلق — **لازم
/// أن يكون دالة top-level** (بلا `@pragma` تُقصف بالـrelease فينكسر وصول
/// الرسائل بالخلفية). يُسجَّل قبل أي شيء بـ[PushNotificationService.init].
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  debugPrint('FCM background message: ${message.messageId}');
  // رسالة Push حقيقية وصلت والتطبيق مغلق — تُسجَّل بالسجل الفعلي (بند ٤-١)
  // بمعرّف الرسالة نفسه كي لا تتكرر عند إعادة التسليم.
  final notification = message.notification;
  if (notification == null) return;
  await NotificationHistoryStore.record(
    id: 'push_${message.messageId ?? DateTime.now().millisecondsSinceEpoch}',
    title: notification.title ?? 'هُمَام',
    body: notification.body ?? '',
    category: 'occasions',
  );
}

/// خدمة الإشعارات الفورية (Push) — **بنية تحتية (scaffolding)**: تطلب الإذن،
/// تجلب الـtoken (يُطبع الآن؛ تُخزَّن/تُرفع لخادم لاحقاً)، وتُظهر رسائل
/// الواجهة الأمامية عبر قناة `AdhanNotificationService` الموجودة.
///
/// **ملاحظة مهمة:** لا يوجد خادم يرسل رسائل بعد — هذه الخدمة لا تُنتج أي
/// إشعار فعلي بذاتها. الإشعارات الحالية بالتطبيق كلها **محلية** (تُجدوَل من
/// الجهاز نفسه عبر `AdhanNotificationService`) وتعمل بلا إنترنت. لتفعيل
/// Push حقيقي: أضِف مفتاح FCM بالـFirebase Console + خادم/Cloud Function
/// (يحتاج خطة Blaze) يرسل الرسائل. راجع `تقرير_المراجعة_وخطة_الإصلاح.md`.
class PushNotificationService {
  PushNotificationService._();
  static final PushNotificationService instance = PushNotificationService._();

  static const int _alertIdBase = 900000;

  Future<void> init() async {
    try {
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      final messaging = FirebaseMessaging.instance;

      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        return;
      }

      try {
        final token = await messaging.getToken();
        // لا نطبع التوكن بكامل قيمته بالسجلات العامة؛ يكفي تأكيد وجوده لمرحلة
        // البنية التحتية (سيُرفع لخادم لاحقاً لا للسجل).
        debugPrint('FCM token acquired: ${token != null && token.isNotEmpty}');
      } catch (e) {
        debugPrint('FCM getToken تعذّر: $e');
      }

      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );
      FirebaseMessaging.onMessage.listen(_showForeground);
    } catch (e) {
      debugPrint('PushNotificationService.init فشل/تعذّر: $e');
    }
  }

  /// يعرض رسالة الـPush الواصلة والتطبيق بالأمام عبر قناة الإشعارات
  /// الموجودة (`showInstantAlert`) — بلا إنترنت/بلا خادم هذا لا يُستدعى.
  void _showForeground(RemoteMessage message) {
    final notification = message.notification;
    if (notification == null) return;
    final id = _alertIdBase +
        ((message.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch)
                .abs() %
            1000);
    unawaited(
      AdhanNotificationService.instance.showInstantAlert(
        id: id,
        title: notification.title ?? 'هُمَام',
        body: notification.body ?? '',
      ),
    );
  }
}
