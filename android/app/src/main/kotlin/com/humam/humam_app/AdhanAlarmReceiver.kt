package com.humam.humam_app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.PowerManager
import android.util.Log
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat

class AdhanAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            ACTION_FIRE_ADHAN -> handleFireAdhan(context, intent)
            ACTION_STOP_ADHAN -> {
                val notifId = intent.getIntExtra(AdhanPlaybackService.EXTRA_NOTIF_ID, -1)
                try {
                    context.stopService(Intent(context, AdhanPlaybackService::class.java))
                } catch (_: Exception) {}
                if (notifId != -1) {
                    try {
                        NotificationManagerCompat.from(context).cancel(notifId)
                    } catch (_: Exception) {}
                }
            }
        }
    }

    private fun handleFireAdhan(context: Context, intent: Intent) {
        val pm = context.getSystemService(Context.POWER_SERVICE) as? PowerManager
        val wakeLock = pm?.newWakeLock(
            PowerManager.PARTIAL_WAKE_LOCK,
            "HumamApp:AdhanAlarmWakeLock",
        )
        try {
            wakeLock?.acquire(15_000L)
        } catch (_: Exception) {}

        val serviceIntent = Intent(context, AdhanPlaybackService::class.java).apply {
            action = AdhanPlaybackService.ACTION_START_ADHAN
            putExtra(
                AdhanPlaybackService.EXTRA_NOTIF_ID,
                intent.getIntExtra(AdhanPlaybackService.EXTRA_NOTIF_ID, 9000),
            )
            putExtra(
                AdhanPlaybackService.EXTRA_PRAYER_KEY,
                intent.getStringExtra(AdhanPlaybackService.EXTRA_PRAYER_KEY) ?: "prayer",
            )
            putExtra(
                AdhanPlaybackService.EXTRA_PRAYER_NAME_AR,
                intent.getStringExtra(AdhanPlaybackService.EXTRA_PRAYER_NAME_AR) ?: "الصلاة",
            )
            putExtra(
                AdhanPlaybackService.EXTRA_VOICE_ID,
                intent.getStringExtra(AdhanPlaybackService.EXTRA_VOICE_ID) ?: "system",
            )
            putExtra(
                AdhanPlaybackService.EXTRA_MODE,
                intent.getStringExtra(AdhanPlaybackService.EXTRA_MODE) ?: "adhan",
            )
        }

        try {
            ContextCompat.startForegroundService(context, serviceIntent)
        } catch (e: Exception) {
            Log.e(TAG, "Failed to start AdhanPlaybackService", e)
        } finally {
            try {
                if (wakeLock?.isHeld == true) wakeLock.release()
            } catch (_: Exception) {}
        }
    }

    companion object {
        const val TAG = "AdhanAlarmReceiver"
        const val ACTION_FIRE_ADHAN = "com.humam.humam_app.ACTION_FIRE_ADHAN"
        const val ACTION_STOP_ADHAN = "com.humam.humam_app.ACTION_STOP_ADHAN"
    }
}

class AdhanBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        if (action == Intent.ACTION_BOOT_COMPLETED ||
            action == Intent.ACTION_MY_PACKAGE_REPLACED ||
            action == "android.intent.action.QUICKBOOT_POWERON" ||
            action == "com.htc.intent.action.QUICKBOOT_POWERON"
        ) {
            AdhanAlarmScheduler.reschedulePersistedAlarms(context)
        }
    }
}
