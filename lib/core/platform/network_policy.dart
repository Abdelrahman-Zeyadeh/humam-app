import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/user/user_prefs.dart' show sharedPreferencesProvider;

const kDownloadsWifiOnlyKey = 'downloads_wifi_only';

/// سياسة التنزيل عبر الشبكة (Wi-Fi فقط عند التفعيل) باستخدام قناة أندرويد
/// أصلية خفيفة بدون إضافة حزمة خارجية.
class NetworkPolicy {
  NetworkPolicy._();

  static const _channel = MethodChannel('com.humam.humam_app/network');

  /// `true` إذا كان الجهاز متصلاً بشبكة Wi-Fi / Ethernet / غير محدودة،
  /// أو على منصات سطح المكتب / الاختبارات (حتى لا يتعطّل التنزيل).
  static Future<bool> isWifiOrUnmetered() async {
    if (kIsWeb || !Platform.isAndroid) return true;
    try {
      final result = await _channel.invokeMethod<bool>('isWifiOrUnmetered');
      return result ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<bool> isWifiOnlyEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(kDownloadsWifiOnlyKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// يعيد `true` إذا كان مسموحاً بالتنزيل الآن وفق تفضيل المستخدم.
  static Future<bool> canDownloadNow() async {
    final wifiOnly = await isWifiOnlyEnabled();
    if (!wifiOnly) return true;
    return await isWifiOrUnmetered();
  }
}

class WifiOnlyDownloadsNotifier extends Notifier<bool> {
  @override
  bool build() {
    return ref.watch(sharedPreferencesProvider).getBool(kDownloadsWifiOnlyKey) ??
        false;
  }

  Future<void> set(bool enabled) async {
    state = enabled;
    await ref
        .read(sharedPreferencesProvider)
        .setBool(kDownloadsWifiOnlyKey, enabled);
  }
}

final wifiOnlyDownloadsProvider =
    NotifierProvider<WifiOnlyDownloadsNotifier, bool>(
      WifiOnlyDownloadsNotifier.new,
    );
