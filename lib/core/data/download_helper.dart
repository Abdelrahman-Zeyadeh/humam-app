import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:dio/dio.dart';

import '../platform/network_policy.dart';

/// نتيجة استدعاء واحد لـ[downloadResumable].
class DownloadResult {
  const DownloadResult({
    required this.success,
    this.errorMessage,
    this.cancelled = false,
    this.permanent = false,
  });

  final bool success;
  final String? errorMessage;

  /// `true` لو أُلغي التنزيل عمداً (`CancelToken`) — ليس فشلاً حقيقياً،
  /// المستدعي عادة لا يعرض رسالة خطأ لهذه الحالة.
  final bool cancelled;

  /// `true` لأخطاء لا جدوى من إعادة المحاولة معها فوراً (404 / 403 /
  /// بوابة HTML / سياسة Wi-Fi فقط) لمنع تعليق التنزيل لدقائق.
  final bool permanent;
}

/// عميل Dio موحَّد لكل خدمات التنزيل، بمهل صريحة — بلاها، انقطاع الشبكة
/// الصامت (بلا FIN/RST) يترك طلب التنزيل معلّقاً للأبد بلا خطأ ولا تقدّم.
/// نفس القيم المستخدمة في `adhan_download_service.dart`: مهلة الاتصال ١٥ث
/// ومهلة ما بين الدفعات ٣٠ث (مهلة الاستقبال في Dio بين كل دفعة وأخرى، لا
/// للملف كامل — التنزيلات الكبيرة البطيئة لا تتأثر ما دامت تتقدّم).
Dio createDownloadDio() => Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 12),
        receiveTimeout: const Duration(seconds: 20),
        sendTimeout: const Duration(seconds: 15),
        followRedirects: true,
        maxRedirects: 8,
        headers: {
          'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36 HumamApp/1.0',
          'Accept-Encoding': 'identity',
        },
      ),
    );

/// هل الخطأ نهائي ولا فائدة من إعادة المحاولة التلقائية معه؟
bool _isPermanentDioError(Object error) {
  if (error is DioException) {
    final code = error.response?.statusCode;
    if (code == 400 || code == 401 || code == 403 || code == 404 || code == 410) {
      return true;
    }
    if (error.type == DioExceptionType.badCertificate) return true;
  }
  return false;
}

/// يحوّل أي خطأ شبكة/Dio إلى رسالة عربية واضحة ومحددة للمستخدم.
String formatDownloadError(Object error, {String? resourceLabel}) {
  final target = resourceLabel != null ? ' ($resourceLabel)' : '';
  if (error is DioException) {
    final code = error.response?.statusCode;
    if (code == 404) {
      return 'الملف غير متوفر على الخادم حالياً (رمز 404)$target';
    }
    if (code == 403) {
      return 'تعذّر الوصول للملف من الخادم (رمز 403)$target';
    }
    if (code == 429) {
      return 'ضغط مؤقت على الخادم — يرجى المحاولة بعد قليل (رمز 429)$target';
    }
    if (code != null && code >= 500) {
      return 'عطل مؤقت في الخادم (رمز $code)$target';
    }
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return 'انتهت مهلة الاتصال بالخادم — تحقّق من سرعة الإنترنت وأعد المحاولة$target';
      case DioExceptionType.connectionError:
        return 'لا يوجد اتصال بالإنترنت أو تعذّر الوصول للخادم$target';
      case DioExceptionType.badCertificate:
        return 'تعذّر التحقق من شهادة الأمان للخادم$target';
      case DioExceptionType.cancel:
        return 'تم إلغاء التنزيل';
      case DioExceptionType.badResponse:
        return 'رفض الخادم الطلب${code != null ? ' (رمز $code)' : ''}$target';
      case DioExceptionType.unknown:
        final msg = error.message ?? error.error?.toString() ?? '';
        if (msg.contains('SocketException') || msg.contains('Failed host lookup')) {
          return 'تعذّر الاتصال بالإنترنت — تحقّق من الشبكة وأعد المحاولة$target';
        }
        return 'تعذّر التنزيل بسبب خطأ في الاتصال$target';
    }
  }
  return 'تعذّر التنزيل$target: $error';
}

/// تنزيل ملف واحد بدعم **استئناف حقيقي على مستوى البايت** — يُستخدَم من
/// `font_download_service.dart`/`audio_download_service.dart`/
/// `tafsir_download_service.dart` بدل كل واحد يعيد كتابة نفس منطق
/// `Dio().download()` بمفرده (كان `.part` يُستبدَل بالكامل من الصفر بكل
/// محاولة، رغم تعليق `pubspec.yaml` القديم الذي يدّعي "استئناف بـ HTTP
/// Range" زوراً — لا رابط فعلي كان يُرسِل ترويسة `Range` قط).
///
/// الآلية: لو وُجد ملف `.part` سابق بجانب [destination] بحجم أكبر من صفر،
/// يُرسَل `Range: bytes=<length>-` ويُكتَب الجزء الجديد بوضع "إلحاق"
/// (`FileAccessMode.append`) بدل الكتابة من الصفر. لو تجاهل السيرفر ترويسة
/// `Range` (رجع ٢٠٠ بدل ٢٠٦ الجزئي المتوقَّع) — حالة مواقع لا تدعم
/// الاستئناف الجزئي — يُحذَف `.part` الفاسد ويُعاد التنزيل بالكامل من
/// الصفر مرّة واحدة تلقائياً بدل تعطّب الملف بدمج محتويين مختلفين. عند
/// الاكتمال يتحقّق أن الحجم النهائي يطابق `Content-Length` (لو معروفاً)
/// قبل إعادة تسمية `.part` ذرّياً لمسار [destination] النهائي — لا يُحذَف
/// `.part` **إلا** عند النجاح الكامل؛ عند أي فشل يبقى الجزء المُنزَّل فعلياً
/// بمكانه ليُستأنف بالمحاولة التالية بدل إعادة التنزيل من الصفر.
Future<DownloadResult> downloadResumable({
  required Dio dio,
  required String url,
  required File destination,
  CancelToken? cancelToken,
  void Function(int received, int total)? onProgress,
  int retryDepth = 0,
  bool bypassWifiCheck = false,
}) async {
  if (!bypassWifiCheck && retryDepth == 0) {
    final allowed = await NetworkPolicy.canDownloadNow();
    if (!allowed) {
      return const DownloadResult(
        success: false,
        permanent: true,
        errorMessage:
            'التنزيل عبر Wi-Fi فقط مفعّل — اتصل بشبكة Wi-Fi أو عطّل الخيار من الإعدادات',
      );
    }
  }
  if (!await destination.parent.exists()) {
    await destination.parent.create(recursive: true);
  }
  final partFile = File('${destination.path}.part');
  try {
    final existingLength = await partFile.exists() ? await partFile.length() : 0;
    final useRange = existingLength > 0 && retryDepth == 0;

    final Response response;
    try {
      response = await dio.download(
        url,
        partFile.path,
        cancelToken: cancelToken,
        deleteOnError: false,
        fileAccessMode: useRange ? FileAccessMode.append : FileAccessMode.write,
        options: useRange
            ? Options(
                headers: {
                  HttpHeaders.rangeHeader: 'bytes=$existingLength-',
                  HttpHeaders.acceptEncodingHeader: 'identity',
                },
              )
            : Options(headers: {HttpHeaders.acceptEncodingHeader: 'identity'}),
        onReceiveProgress: onProgress == null
            ? null
            : (received, total) {
                final totalKnown = total > 0 ? total + (useRange ? existingLength : 0) : total;
                onProgress(received + (useRange ? existingLength : 0), totalKnown);
              },
      );
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        return const DownloadResult(success: false, cancelled: true);
      }
      if (e.response?.statusCode == 416 && retryDepth < 2) {
        if (await partFile.exists()) {
          try {
            await partFile.delete();
          } catch (_) {}
        }
        return await downloadResumable(
          dio: dio,
          url: url,
          destination: destination,
          cancelToken: cancelToken,
          onProgress: onProgress,
          retryDepth: retryDepth + 1,
        );
      }
      rethrow;
    }

    // حماية ضد حفظ صفحة HTML (صفحة خطأ أو بوابة شبكة Wi-Fi) كملف صوت/خط.
    final contentType =
        response.headers.value(Headers.contentTypeHeader)?.toLowerCase() ?? '';
    if (contentType.contains('text/html')) {
      if (await partFile.exists()) {
        try {
          await partFile.delete();
        } catch (_) {}
      }
      return const DownloadResult(
        success: false,
        permanent: true,
        errorMessage: 'أعاد الخادم صفحة غير صالحة بدل الملف المطلوب',
      );
    }

    if (useRange && response.statusCode != 206) {
      if (await partFile.exists()) await partFile.delete();
      if (retryDepth < 2) {
        return await downloadResumable(
          dio: dio,
          url: url,
          destination: destination,
          cancelToken: cancelToken,
          onProgress: onProgress,
          retryDepth: retryDepth + 1,
        );
      }
      return const DownloadResult(
        success: false,
        errorMessage: 'تعذّر استئناف التنزيل من الخادم — أعد المحاولة',
      );
    }

    final length = await partFile.length();
    if (length == 0) {
      if (await partFile.exists()) await partFile.delete();
      return const DownloadResult(success: false, errorMessage: 'الملف الناتج فارغ');
    }

    final contentEncoding =
        response.headers.value(HttpHeaders.contentEncodingHeader)?.toLowerCase();
    final isIdentity =
        contentEncoding == null ||
        contentEncoding.isEmpty ||
        contentEncoding == 'identity';
    final contentLengthHeader = response.headers.value(Headers.contentLengthHeader);
    final receivedThisRequest = contentLengthHeader != null ? int.tryParse(contentLengthHeader) : null;
    if (useRange && isIdentity && receivedThisRequest != null && receivedThisRequest > 0) {
      final expectedFinalLength = existingLength + receivedThisRequest;
      if (length != expectedFinalLength) {
        return const DownloadResult(
          success: false,
          errorMessage: 'حجم الملف غير مكتمل — سيُستأنف بالمحاولة القادمة',
        );
      }
    } else if (!useRange && isIdentity && receivedThisRequest != null && receivedThisRequest > 0) {
      // في بعض تحويلات archive.org أو الخوادم الوسيطة قد يختلف الحجم قليلاً
      // فقط نرفض إذا كان الملف ناقصاً بوضوح.
      if (length < receivedThisRequest) {
        return const DownloadResult(
          success: false,
          errorMessage: 'حجم الملف غير مكتمل — سيُستأنف بالمحاولة القادمة',
        );
      }
    }

    if (await destination.exists()) await destination.delete();
    await partFile.rename(destination.path);
    return const DownloadResult(success: true);
  } catch (e) {
    return DownloadResult(
      success: false,
      permanent: _isPermanentDioError(e),
      errorMessage: formatDownloadError(e),
    );
  }
}

/// فك ضغط ملف أرشيف [zipFile] إلى مجلد [targetDir] دَفقيّاً بدون استهلاك الذاكرة.
Future<void> extractZipToDirectory({
  required File zipFile,
  required Directory targetDir,
}) async {
  if (!await targetDir.exists()) {
    await targetDir.create(recursive: true);
  }
  await extractFileToDisk(zipFile.path, targetDir.path);
}

/// تنزيل حزمة مضغوطة (.zip) مع دعم الاستئناف (HTTP Range) وفك ضغطها ذرّياً في [targetDir].
Future<DownloadResult> downloadAndExtractZip({
  required Dio dio,
  required String url,
  required File zipDestination,
  required Directory targetDir,
  CancelToken? cancelToken,
  void Function(int received, int total)? onProgress,
}) async {
  final result = await downloadResumable(
    dio: dio,
    url: url,
    destination: zipDestination,
    cancelToken: cancelToken,
    onProgress: onProgress,
  );
  if (!result.success) return result;

  try {
    await extractZipToDirectory(zipFile: zipDestination, targetDir: targetDir);
    if (await zipDestination.exists()) {
      await zipDestination.delete();
    }
    return const DownloadResult(success: true);
  } catch (e) {
    return DownloadResult(success: false, errorMessage: 'تعذّر فك ضغط الحزمة: $e');
  }
}
