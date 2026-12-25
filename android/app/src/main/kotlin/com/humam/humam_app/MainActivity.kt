package com.humam.humam_app

import android.app.NotificationManager
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.Settings
import android.util.Log
import androidx.core.content.FileProvider
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

// `AudioServiceActivity` (لا `FlutterActivity` العادية) — يعيد استخدام نفس
// محرّك Flutter المشترك اللي تديره خدمة audio_service بالخلفية
// (AudioServicePlugin.getFlutterEngine). بدونها كل الواجهة تشتغل بمحرّك
// Flutter ثانٍ منفصل، فيُنفَّذ main() مرتين فعلياً على الجهاز — وهذا سبب
// عطلين حقيقيين رُصدا فعلياً بجهاز أندرويد حقيقي (ALI NX1):
// ١) IllegalStateException من AudioServicePlugin ("wrongEngineDetected")
//    عند أي نداء تحكّم صوتي.
// ٢) SqliteException "database is locked" عند فتح user.db، لأن نسختي
//    main() يفتحان نفس الملف بترقية مخطط متزامنة.
class MainActivity : AudioServiceActivity() {
    private var tasmeeChannel: TasmeeChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        tasmeeChannel?.dispose()
        tasmeeChannel = TasmeeChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        // قناة حفظ الصور بالمعرض عبر MediaStore (أندرويد 10+ التخزين
        // المقصّى Scoped Storage). كانت الكتابة المباشرة لمسار
        // `/storage/emulated/0/Pictures/Humam` تفشل على كل الأجهزة الحديثة
        // (بلا إذن WRITE_EXTERNAL_STORAGE ولا requestLegacyExternalStorage)
        // وكان التطبيق يعرض "حُفظت بنجاح" رغم الفشل. راجع الجانب Dart
        // بـ`lib/core/platform/gallery_saver.dart`.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.humam.humam_app/media_store",
        ).setMethodCallHandler { call, result ->
            if (call.method == "saveImageToGallery") {
                val bytes = call.argument<ByteArray>("bytes")
                val displayName = call.argument<String>("displayName")
                    ?: "humam_image_${System.currentTimeMillis()}.png"
                if (bytes == null) {
                    result.error("bad_arguments", "bytes is null", null)
                    return@setMethodCallHandler
                }
                result.success(saveImageToGallery(bytes, displayName))
            } else if (call.method == "saveFileToHumamFolder") {
                val bytes = call.argument<ByteArray>("bytes")
                val fileName = call.argument<String>("fileName")
                    ?: "humam_file_${System.currentTimeMillis()}"
                val mimeType = call.argument<String>("mimeType")
                    ?: "application/octet-stream"
                if (bytes == null) {
                    result.error("bad_arguments", "bytes is null", null)
                    return@setMethodCallHandler
                }
                result.success(saveFileToHumamFolder(bytes, fileName, mimeType))
            } else {
                result.notImplemented()
            }
        }

        // قناة وضع "لا تُزعجني وقت القراءة" — راجع توثيق إذن
        // ACCESS_NOTIFICATION_POLICY بـ`AndroidManifest.xml` والجانب
        // Dart بـ`lib/core/platform/dnd_service.dart`. غير مُختبرة بجهاز
        // فعلي بعد.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.humam.humam_app/dnd",
        ).setMethodCallHandler { call, result ->
            val notificationManager =
                getSystemService(NOTIFICATION_SERVICE) as? NotificationManager
            when (call.method) {
                "isPolicyAccessGranted" -> {
                    result.success(notificationManager?.isNotificationPolicyAccessGranted ?: false)
                }
                "openPolicyAccessSettings" -> {
                    try {
                        startActivity(
                            Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS)
                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                        )
                        result.success(true)
                    } catch (e: Exception) {
                        Log.e(TAG, "فتح إعدادات سياسة الإشعارات فشل", e)
                        result.success(false)
                    }
                }
                "setDndActive" -> {
                    val active = call.argument<Boolean>("active") ?: false
                    if (notificationManager == null ||
                        notificationManager.isNotificationPolicyAccessGranted != true
                    ) {
                        // فشل صامت (`false`) بدل استثناء — الجانب Dart يتحقّق
                        // من الإذن أولاً أصلاً، هذا فقط حارس أخير.
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    try {
                        notificationManager.setInterruptionFilter(
                            if (active) {
                                NotificationManager.INTERRUPTION_FILTER_NONE
                            } else {
                                NotificationManager.INTERRUPTION_FILTER_ALL
                            },
                        )
                        result.success(true)
                    } catch (e: Exception) {
                        Log.e(TAG, "ضبط فلتر المقاطعة فشل", e)
                        result.success(false)
                    }
                }
                else -> result.notImplemented()
            }
        }

        // قناة خدمة الذكر والتسبيح العائم فوق التطبيقات الأخرى
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.humam.humam_app/floating_dhikr",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "canDrawOverlays" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        result.success(Settings.canDrawOverlays(this))
                    } else {
                        result.success(true)
                    }
                }
                "requestOverlayPermission" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        try {
                            val intent = Intent(
                                Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                                android.net.Uri.parse("package:$packageName"),
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            val intent = Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION)
                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                            result.success(true)
                        }
                    } else {
                        result.success(true)
                    }
                }
                "startFloatingDhikr" -> {
                    val dhikrText = call.argument<String>("dhikrText")
                    val count = call.argument<Int>("count") ?: 0
                    val totalCount = call.argument<Int>("totalCount") ?: 0
                    val target = call.argument<Int>("target") ?: 0
                    val intent = Intent(this, FloatingDhikrService::class.java).apply {
                        if (!dhikrText.isNullOrEmpty()) {
                            putExtra("dhikr_text", dhikrText)
                        }
                        putExtra("count", count)
                        putExtra("total_count", totalCount)
                        putExtra("target", target)
                    }
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            startForegroundService(intent)
                        } else {
                            startService(intent)
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        Log.e(TAG, "تشغيل خدمة الذكر العائم فشل", e)
                        result.success(false)
                    }
                }
                "stopFloatingDhikr" -> {
                    try {
                        val intent = Intent(this, FloatingDhikrService::class.java).apply {
                            action = FloatingDhikrService.ACTION_STOP
                        }
                        startService(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "isFloatingDhikrActive" -> {
                    result.success(FloatingDhikrService.isRunning)
                }
                "getFloatingState" -> {
                    result.success(
                        mapOf(
                            "isActive" to FloatingDhikrService.isRunning,
                            "count" to FloatingDhikrService.currentCount,
                            "totalCount" to FloatingDhikrService.currentTotalCount,
                            "target" to FloatingDhikrService.currentTarget,
                            "dhikrText" to FloatingDhikrService.currentDhikrText
                        )
                    )
                }
                "updateFloatingDhikr" -> {
                    val dhikrText = call.argument<String>("dhikrText") ?: ""
                    FloatingDhikrService.updateDhikr(dhikrText)
                    result.success(true)
                }
                "updateFloatingCounts" -> {
                    val count = call.argument<Int>("count") ?: 0
                    val totalCount = call.argument<Int>("totalCount") ?: 0
                    val target = call.argument<Int>("target") ?: 0
                    FloatingDhikrService.updateCounts(count, totalCount, target)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        // قناة فحص نوع الشبكة لسياسة «التنزيل عبر Wi-Fi فقط»
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.humam.humam_app/network",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "isWifiOrUnmetered" -> {
                    try {
                        val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
                        val network = cm?.activeNetwork
                        val caps = if (network != null) cm.getNetworkCapabilities(network) else null
                        val allowed = if (caps == null) {
                            false
                        } else {
                            caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) ||
                                caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) ||
                                caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED)
                        }
                        result.success(allowed)
                    } catch (e: Exception) {
                        Log.e(TAG, "فحص حالة شبكة Wi-Fi فشل", e)
                        result.success(true)
                    }
                }
                else -> result.notImplemented()
            }
        }

        // قناة إبقاء الشاشة مضاءة أثناء القراءة (Wakelock)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.humam.humam_app/screen",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "keepScreenOn" -> {
                    val enable = call.argument<Boolean>("enable") ?: false
                    try {
                        runOnUiThread {
                            if (enable) {
                                window.addFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            } else {
                                window.clearFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            }
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        Log.e(TAG, "ضبط إبقاء الشاشة فشل", e)
                        result.success(false)
                    }
                }
                else -> result.notImplemented()
            }
        }

        // قناة التحقق من التحديث وتثبيت ملف APK محلياً داخل التطبيق
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.humam.humam_app/updater",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getAppVersion" -> {
                    try {
                        val pkgInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            packageManager.getPackageInfo(
                                packageName,
                                android.content.pm.PackageManager.PackageInfoFlags.of(0),
                            )
                        } else {
                            @Suppress("DEPRECATION")
                            packageManager.getPackageInfo(packageName, 0)
                        }
                        result.success(pkgInfo.versionName ?: "1.0.4")
                    } catch (e: Exception) {
                        result.success("1.0.4")
                    }
                }
                "getAppCacheDir" -> {
                    result.success(cacheDir.absolutePath)
                }
                "getSupportedAbis" -> {
                    result.success(Build.SUPPORTED_ABIS.toList())
                }
                "installApk" -> {
                    val path = call.argument<String>("path")
                    if (path.isNullOrEmpty()) {
                        result.success(mapOf("status" to "error", "message" to "مسار الحزمة فارغ"))
                        return@setMethodCallHandler
                    }
                    val apkFile = File(path)
                    if (!apkFile.exists()) {
                        result.success(mapOf("status" to "error", "message" to "ملف التحديث غير موجود"))
                        return@setMethodCallHandler
                    }
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                        !packageManager.canRequestPackageInstalls()
                    ) {
                        try {
                            val permIntent = Intent(
                                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:$packageName"),
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(permIntent)
                            result.success(mapOf("status" to "needs_permission"))
                        } catch (e: Exception) {
                            Log.e(TAG, "تعذر فتح إذن تثبيت الحزم", e)
                            result.success(mapOf("status" to "error", "message" to e.localizedMessage))
                        }
                        return@setMethodCallHandler
                    }
                    try {
                        val apkUri = FileProvider.getUriForFile(
                            this,
                            "$packageName.fileprovider",
                            apkFile,
                        )
                        val installIntent = Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(apkUri, "application/vnd.android.package-archive")
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        startActivity(installIntent)
                        result.success(mapOf("status" to "launched"))
                    } catch (e: Exception) {
                        Log.e(TAG, "فشل تشغيل مثبت APK", e)
                        result.success(mapOf("status" to "error", "message" to (e.localizedMessage ?: "فشل التثبيت")))
                    }
                }
                else -> result.notImplemented()
            }
        }

        // قناة جدولة وتشغيل الأذان الأصلي في الخلفية عبر AlarmManager + ForegroundService
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.humam.humam_app/adhan_alarm",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "scheduleAlarms" -> {
                    val raw = call.argument<List<Map<String, Any?>>>("alarms") ?: emptyList()
                    AdhanAlarmScheduler.scheduleAll(applicationContext, raw)
                    result.success(true)
                }
                "cancelAllAlarms" -> {
                    AdhanAlarmScheduler.cancelAll(applicationContext)
                    result.success(true)
                }
                "scheduleTestAdhan" -> {
                    val voiceId = call.argument<String>("voiceId") ?: "system"
                    val delaySeconds = call.argument<Int>("delaySeconds") ?: 5
                    AdhanAlarmScheduler.scheduleTestAdhan(applicationContext, voiceId, delaySeconds)
                    result.success(true)
                }
                "stopAdhan" -> {
                    try {
                        stopService(Intent(applicationContext, AdhanPlaybackService::class.java))
                    } catch (_: Exception) {}
                    result.success(true)
                }
                "canScheduleExactAlarms" -> {
                    result.success(AdhanAlarmScheduler.canScheduleExactAlarms(applicationContext))
                }
                "isIgnoringBatteryOptimizations" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        val pm = getSystemService(POWER_SERVICE) as? android.os.PowerManager
                        result.success(pm?.isIgnoringBatteryOptimizations(packageName) ?: true)
                    } else {
                        result.success(true)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun saveImageToGallery(bytes: ByteArray, displayName: String): Map<String, Any?> {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            saveViaMediaStore(bytes, displayName)
        } else {
            saveLegacy(bytes, displayName)
        }
    }

    /// حفظ ملف عام في `Download/Humam` عبر MediaStore (أندرويد ١٠+) بلا إذن تخزين.
    private fun saveFileToHumamFolder(
        bytes: ByteArray,
        fileName: String,
        mimeType: String,
    ): Map<String, Any?> {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val resolver = applicationContext.contentResolver
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, fileName)
                put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
                put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/Humam")
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            val uri = try {
                resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
            } catch (e: Exception) {
                Log.w(TAG, "Downloads insert failed", e)
                null
            } ?: return mapOf("saved" to false, "inGallery" to false)
            return try {
                resolver.openOutputStream(uri)?.use { it.write(bytes) }
                    ?: return mapOf("saved" to false, "inGallery" to false)
                values.clear()
                values.put(MediaStore.MediaColumns.IS_PENDING, 0)
                resolver.update(uri, values, null, null)
                mapOf("saved" to true, "inGallery" to true, "uri" to uri.toString())
            } catch (e: Exception) {
                try { resolver.delete(uri, null, null) } catch (_: Exception) {}
                Log.w(TAG, "Downloads write failed", e)
                mapOf("saved" to false, "inGallery" to false)
            }
        } else {
            val dir = File(
                Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
                "Humam",
            )
            try {
                dir.mkdirs()
                val out = File(dir, fileName)
                out.writeBytes(bytes)
                mapOf("saved" to true, "inGallery" to true, "path" to out.absolutePath)
            } catch (e: Exception) {
                Log.w(TAG, "Legacy Download/Humam write failed", e)
                mapOf("saved" to false, "inGallery" to false)
            }
        }
    }

    /// حفظ عبر MediaStore على أندرويد ١٠+ — يظهر بالمعرض فوراً، ويسجّل
    /// في `Pictures/Humam` بلا أي إذن. `IS_PENDING` يخفي الصورة أثناء
    /// الكتابة، ويُرفع عند الاكتمال حتى لا يظهر مقطوع بمعرض المستخدم.
    private fun saveViaMediaStore(bytes: ByteArray, displayName: String): Map<String, Any?> {
        val resolver = applicationContext.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, displayName)
            put(MediaStore.MediaColumns.MIME_TYPE, "image/png")
            put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_PICTURES + "/Humam")
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val uri = try {
            resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
        } catch (e: Exception) {
            Log.e(TAG, "MediaStore insert failed", e)
            null
        }
        if (uri == null) {
            return mapOf("saved" to false, "inGallery" to false, "path" to "")
        }
        return try {
            resolver.openOutputStream(uri)?.use { it.write(bytes) }
                ?: return mapOf("saved" to false, "inGallery" to false, "path" to "")
            values.clear()
            values.put(MediaStore.MediaColumns.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
            mapOf("saved" to true, "inGallery" to true, "uri" to uri.toString())
        } catch (e: Exception) {
            // لا تترك إدراجاً فارغاً أوكسر معلقاً بالمعرض عند الفشل.
            try {
                resolver.delete(uri, null, null)
            } catch (e2: Exception) {
                Log.w(TAG, "cleanup failed after MediaStore write error", e2)
            }
            Log.e(TAG, "MediaStore write failed", e)
            mapOf("saved" to false, "inGallery" to false, "path" to "")
        }
    }

    /// أندرويد ٩ فأقل: الكتابة المباشرة لمسار عام تحتاج إذن
    /// `WRITE_EXTERNAL_STORAGE` غير المطلوب هنا — نحاول أولاً (يَنجح فقط
    /// لو كان الإذن مُنحاً خارجياً)، وعند الفشل نلجأ لمجلد التطبيق الخارجي
    /// القابل للكتابة دائماً مع إعلام صادق بعدم ظهوره بالمعرض.
    private fun saveLegacy(bytes: ByteArray, displayName: String): Map<String, Any?> {
        val publicDir = File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES),
            "Humam",
        )
        try {
            publicDir.mkdirs()
            val target = File(publicDir, displayName)
            target.writeBytes(bytes)
            return mapOf("saved" to true, "inGallery" to true, "path" to target.absolutePath)
        } catch (e: Exception) {
            return try {
                val appDir = getExternalFilesDir(Environment.DIRECTORY_PICTURES)
                requireNotNull(appDir) { "no external files dir" }
                appDir.mkdirs()
                val target = File(appDir, displayName)
                target.writeBytes(bytes)
                mapOf("saved" to true, "inGallery" to false, "path" to target.absolutePath)
            } catch (e2: Exception) {
                Log.e(TAG, "legacy save failed", e2)
                mapOf("saved" to false, "inGallery" to false, "path" to "")
            }
        }
    }

    override fun onDestroy() {
        tasmeeChannel?.dispose()
        tasmeeChannel = null
        super.onDestroy()
    }

    private companion object {
        const val TAG = "HumamMediaStore"
    }
}