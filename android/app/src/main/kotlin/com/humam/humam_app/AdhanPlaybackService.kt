package com.humam.humam_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat

class AdhanPlaybackService : Service() {
    private var mediaPlayer: MediaPlayer? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var audioManager: AudioManager? = null
    private var audioFocusRequest: AudioFocusRequest? = null
    private var currentNotifId: Int = 9000

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val action = intent?.action ?: ACTION_START_ADHAN

        if (action == ACTION_STOP_ADHAN) {
            stopPlaybackAndNotification(cancelNotification = true)
            return START_NOT_STICKY
        }

        val notifId = intent?.getIntExtra(EXTRA_NOTIF_ID, 9000) ?: 9000
        val prayerKey = intent?.getStringExtra(EXTRA_PRAYER_KEY) ?: "prayer"
        val prayerNameAr = intent?.getStringExtra(EXTRA_PRAYER_NAME_AR) ?: "الصلاة"
        val voiceId = intent?.getStringExtra(EXTRA_VOICE_ID) ?: "system"
        val mode = intent?.getStringExtra(EXTRA_MODE) ?: "adhan"
        currentNotifId = notifId

        ensureChannels()

        val isSilentMode = mode == "silent"
        val isSystemVoice = voiceId == "system" || voiceId.isBlank()

        if (isSilentMode) {
            val notif = buildNotification(
                notifId = notifId,
                prayerNameAr = prayerNameAr,
                isSilent = true,
                showStopAction = false,
                channelId = CHANNEL_SILENT,
            )
            startForeground(notifId, notif)
            detachForegroundAndStopSelf()
            return START_NOT_STICKY
        }

        if (isSystemVoice) {
            val notif = buildNotification(
                notifId = notifId,
                prayerNameAr = prayerNameAr,
                isSilent = false,
                showStopAction = false,
                channelId = CHANNEL_SYSTEM,
            )
            startForeground(notifId, notif)
            detachForegroundAndStopSelf()
            return START_NOT_STICKY
        }

        // صوت مؤذن مدمج — القناة بلا صوت نظام لتجنّب التداخل، والصوت يُشغَّل كاملاً عبر MediaPlayer
        val notif = buildNotification(
            notifId = notifId,
            prayerNameAr = prayerNameAr,
            isSilent = false,
            showStopAction = true,
            channelId = CHANNEL_MUAZZIN,
        )
        startForeground(notifId, notif)

        playMuazzinAudio(voiceId, prayerKey)
        return START_NOT_STICKY
    }

    private fun playMuazzinAudio(voiceId: String, prayerKey: String) {
        releasePlayer()

        val notifManager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M &&
            notifManager?.currentInterruptionFilter == NotificationManager.INTERRUPTION_FILTER_NONE
        ) {
            // احترام وضع عدم الإزعاج الكامل (Total Silence)
            detachForegroundAndStopSelf()
            return
        }

        val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
        wakeLock = pm?.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "HumamApp:AdhanAudioWakeLock")
        try {
            wakeLock?.acquire(4 * 60 * 1000L)
        } catch (_: Exception) {}

        requestAudioFocus()

        val downloadedFile = findDownloadedVoiceFile(voiceId)
        val rawResId = resources.getIdentifier(voiceId, "raw", packageName)
        val audioUri: Uri = when {
            downloadedFile != null -> Uri.fromFile(downloadedFile)
            rawResId != 0 -> Uri.parse("android.resource://$packageName/$rawResId")
            else -> {
                // لا نسقط بصمت لصوت مؤذن قديم/آخر (adhan_aqsa) إذا اختار المستخدم
                // مؤذناً مختلفاً ثم حذفه أو لم يكتمل تنزيله — نستخدم نغمة النظام
                // حتى لا يتكرر صوت الأذان القديم خطأً.
                Log.w(TAG, "Voice $voiceId not found locally or in raw resources, falling back to default notification tone")
                RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
            }
        }

        try {
            val player = MediaPlayer()
            player.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build()
            )
            player.setDataSource(applicationContext, audioUri)
            player.setOnCompletionListener {
                // عند انتهاء الأذان، نُبقي الإشعار ظاهرًا في شريط الإشعارات لكن نُنهي خدمة التشغيل
                releasePlayer()
                detachForegroundAndStopSelf()
            }
            player.setOnErrorListener { _, what, extra ->
                Log.e(TAG, "MediaPlayer error for $voiceId ($prayerKey): what=$what extra=$extra")
                releasePlayer()
                detachForegroundAndStopSelf()
                true
            }
            player.prepare()
            player.start()
            mediaPlayer = player
        } catch (e: Exception) {
            Log.e(TAG, "Failed to play adhan audio $voiceId", e)
            releasePlayer()
            detachForegroundAndStopSelf()
        }
    }

    private fun requestAudioFocus() {
        val am = getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        audioManager = am
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build()
                )
                .setAcceptsDelayedFocusGain(false)
                .build()
            audioFocusRequest = req
            am.requestAudioFocus(req)
        } else {
            @Suppress("DEPRECATION")
            am.requestAudioFocus(null, AudioManager.STREAM_ALARM, AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
        }
    }

    private fun abandonAudioFocus() {
        val am = audioManager ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            audioFocusRequest?.let { am.abandonAudioFocusRequest(it) }
            audioFocusRequest = null
        } else {
            @Suppress("DEPRECATION")
            am.abandonAudioFocus(null)
        }
    }

    private fun releasePlayer() {
        try {
            mediaPlayer?.stop()
        } catch (_: Exception) {}
        try {
            mediaPlayer?.release()
        } catch (_: Exception) {}
        mediaPlayer = null
        abandonAudioFocus()
        try {
            if (wakeLock?.isHeld == true) wakeLock?.release()
        } catch (_: Exception) {}
        wakeLock = null
    }

    private fun findDownloadedVoiceFile(voiceId: String): java.io.File? {
        return try {
            val flutterDocsDir = java.io.File(filesDir.parentFile, "app_flutter/adhan_voices")
            for (ext in arrayOf("mp3", "m4a")) {
                val candidate = java.io.File(flutterDocsDir, "$voiceId.$ext")
                if (candidate.exists() && candidate.length() > 1000L) {
                    return candidate
                }
            }
            null
        } catch (_: Exception) {
            null
        }
    }

    private fun stopPlaybackAndNotification(cancelNotification: Boolean) {
        releasePlayer()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(if (cancelNotification) STOP_FOREGROUND_REMOVE else STOP_FOREGROUND_DETACH)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(cancelNotification)
        }
        if (cancelNotification) {
            NotificationManagerCompat.from(this).cancel(currentNotifId)
        }
        stopSelf()
    }

    private fun detachForegroundAndStopSelf() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_DETACH)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(false)
        }
        stopSelf()
    }

    private fun buildNotification(
        notifId: Int,
        prayerNameAr: String,
        isSilent: Boolean,
        showStopAction: Boolean,
        channelId: String,
    ): Notification {
        val openIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val contentPi = PendingIntent.getActivity(
            this,
            notifId,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val title = if (prayerNameAr.contains("تجربة")) {
            "تجربة صوت وإشعار الأذان"
        } else {
            "أذان صلاة $prayerNameAr"
        }
        val body = if (isSilent) {
            "دخل وقت صلاة $prayerNameAr (تنبيه صامت)"
        } else if (prayerNameAr.contains("تجربة")) {
            "صوت المؤذن وإشعار الأذان يعملان بنجاح في الخلفية"
        } else {
            "الله أكبر، الله أكبر — حان موعد صلاة $prayerNameAr"
        }

        val builder = NotificationCompat.Builder(this, channelId)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(
                if (isSilent) NotificationCompat.PRIORITY_DEFAULT
                else NotificationCompat.PRIORITY_MAX
            )
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setContentIntent(contentPi)
            .setAutoCancel(true)

        if (showStopAction) {
            val stopIntent = Intent(this, AdhanAlarmReceiver::class.java).apply {
                action = AdhanAlarmReceiver.ACTION_STOP_ADHAN
                putExtra(EXTRA_NOTIF_ID, notifId)
            }
            val stopPi = PendingIntent.getBroadcast(
                this,
                notifId + 500,
                stopIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            builder.addAction(0, "إيقاف الأذان", stopPi)
            builder.setDeleteIntent(stopPi)
        }

        return builder.build()
    }

    private fun ensureChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return

        if (nm.getNotificationChannel(CHANNEL_MUAZZIN) == null) {
            val ch = NotificationChannel(
                CHANNEL_MUAZZIN,
                "أذان مواقيت الصلاة (صوت المؤذن)",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "تنبيه دخول وقت الصلاة مع تشغيل صوت المؤذن المختار كاملاً"
                setSound(null, null)
                enableVibration(true)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
            nm.createNotificationChannel(ch)
        }

        if (nm.getNotificationChannel(CHANNEL_SYSTEM) == null) {
            val ch = NotificationChannel(
                CHANNEL_SYSTEM,
                "أذان مواقيت الصلاة (نغمة النظام)",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "تنبيه دخول وقت الصلاة بصوت الإشعار الافتراضي للنظام"
                enableVibration(true)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
            nm.createNotificationChannel(ch)
        }

        if (nm.getNotificationChannel(CHANNEL_SILENT) == null) {
            val ch = NotificationChannel(
                CHANNEL_SILENT,
                "تنبيهات صامتة للصلاة",
                NotificationManager.IMPORTANCE_DEFAULT,
            ).apply {
                description = "تنبيه مرئي صامت عند دخول وقت الصلاة"
                setSound(null, null)
                enableVibration(false)
            }
            nm.createNotificationChannel(ch)
        }
    }

    override fun onDestroy() {
        releasePlayer()
        super.onDestroy()
    }

    companion object {
        const val TAG = "AdhanPlaybackService"
        const val ACTION_START_ADHAN = "com.humam.humam_app.ACTION_START_ADHAN"
        const val ACTION_STOP_ADHAN = "com.humam.humam_app.ACTION_STOP_ADHAN"

        const val EXTRA_NOTIF_ID = "notif_id"
        const val EXTRA_PRAYER_KEY = "prayer_key"
        const val EXTRA_PRAYER_NAME_AR = "prayer_name_ar"
        const val EXTRA_VOICE_ID = "voice_id"
        const val EXTRA_MODE = "mode"

        private const val CHANNEL_MUAZZIN = "humam_adhan_muazzin_v1"
        private const val CHANNEL_SYSTEM = "humam_adhan_system_v1"
        private const val CHANNEL_SILENT = "humam_adhan_silent_v1"
    }
}
