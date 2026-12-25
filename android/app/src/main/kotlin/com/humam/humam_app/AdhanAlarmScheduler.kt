package com.humam.humam_app

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject

data class ScheduledAdhanAlarm(
    val id: Int,
    val triggerAtMillis: Long,
    val prayerKey: String,
    val prayerNameAr: String,
    val voiceId: String,
    val mode: String,
)

object AdhanAlarmScheduler {
    private const val TAG = "AdhanAlarmScheduler"
    private const val PREFS_NAME = "humam_adhan_alarms_prefs"
    private const val KEY_ALARMS_JSON = "scheduled_alarms_json"
    private const val TEST_ALARM_ID = 9099

    fun canScheduleExactAlarms(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
            ?: return false
        return alarmManager.canScheduleExactAlarms()
    }

    fun scheduleAll(context: Context, rawAlarms: List<Map<String, Any?>>) {
        cancelAll(context)

        val now = System.currentTimeMillis()
        val parsed = mutableListOf<ScheduledAdhanAlarm>()
        for (item in rawAlarms) {
            val id = (item["id"] as? Number)?.toInt() ?: continue
            val triggerAt = (item["triggerAtMillis"] as? Number)?.toLong() ?: continue
            if (triggerAt <= now) continue
            val prayerKey = item["prayerKey"] as? String ?: "prayer"
            val prayerNameAr = item["prayerNameAr"] as? String ?: "الصلاة"
            val voiceId = item["voiceId"] as? String ?: "system"
            val mode = item["mode"] as? String ?: "adhan"
            if (mode == "off") continue

            parsed.add(
                ScheduledAdhanAlarm(
                    id = id,
                    triggerAtMillis = triggerAt,
                    prayerKey = prayerKey,
                    prayerNameAr = prayerNameAr,
                    voiceId = voiceId,
                    mode = mode,
                )
            )
        }

        saveAlarms(context, parsed)
        for (alarm in parsed) {
            scheduleAlarmInternal(context, alarm)
        }
    }

    fun reschedulePersistedAlarms(context: Context) {
        val now = System.currentTimeMillis()
        val alarms = loadAlarms(context).filter { it.triggerAtMillis > now }
        saveAlarms(context, alarms)
        for (alarm in alarms) {
            scheduleAlarmInternal(context, alarm)
        }
    }

    fun scheduleTestAdhan(context: Context, voiceId: String, delaySeconds: Int = 5) {
        val triggerAt = System.currentTimeMillis() + (delaySeconds.coerceIn(2, 60) * 1000L)
        val testAlarm = ScheduledAdhanAlarm(
            id = TEST_ALARM_ID,
            triggerAtMillis = triggerAt,
            prayerKey = "test",
            prayerNameAr = "تجربة الأذان",
            voiceId = voiceId,
            mode = "adhan",
        )
        scheduleAlarmInternal(context, testAlarm)
    }

    fun cancelAll(context: Context) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
        if (alarmManager != null) {
            val existing = loadAlarms(context)
            for (alarm in existing) {
                val pi = buildExistingAlarmPendingIntent(context, alarm.id)
                if (pi != null) {
                    alarmManager.cancel(pi)
                    pi.cancel()
                }
            }
            for (id in 9000..9049) {
                val pi = buildExistingAlarmPendingIntent(context, id)
                if (pi != null) {
                    alarmManager.cancel(pi)
                    pi.cancel()
                }
            }
            buildExistingAlarmPendingIntent(context, TEST_ALARM_ID)?.let { pi ->
                alarmManager.cancel(pi)
                pi.cancel()
            }
        }
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .remove(KEY_ALARMS_JSON)
            .apply()
    }

    private fun scheduleAlarmInternal(context: Context, alarm: ScheduledAdhanAlarm) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val pendingIntent = buildAlarmPendingIntent(context, alarm)

        try {
            if (canScheduleExactAlarms(context)) {
                val showIntent = PendingIntent.getActivity(
                    context,
                    alarm.id,
                    Intent(context, MainActivity::class.java).apply {
                        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                    },
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )
                alarmManager.setAlarmClock(
                    AlarmManager.AlarmClockInfo(alarm.triggerAtMillis, showIntent),
                    pendingIntent,
                )
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP,
                    alarm.triggerAtMillis,
                    pendingIntent,
                )
            } else {
                alarmManager.set(
                    AlarmManager.RTC_WAKEUP,
                    alarm.triggerAtMillis,
                    pendingIntent,
                )
            }
        } catch (se: SecurityException) {
            Log.w(TAG, "Exact alarm denied, falling back to inexact allowWhileIdle", se)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP,
                    alarm.triggerAtMillis,
                    pendingIntent,
                )
            } else {
                alarmManager.set(AlarmManager.RTC_WAKEUP, alarm.triggerAtMillis, pendingIntent)
            }
        } catch (e: Exception) {
            Log.e(TAG, "Failed to schedule adhan alarm ${alarm.id}", e)
        }
    }

    private fun buildExistingAlarmPendingIntent(
        context: Context,
        alarmId: Int,
    ): PendingIntent? {
        val intent = Intent(context, AdhanAlarmReceiver::class.java).apply {
            action = AdhanAlarmReceiver.ACTION_FIRE_ADHAN
        }
        return PendingIntent.getBroadcast(
            context,
            alarmId,
            intent,
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun buildAlarmPendingIntent(
        context: Context,
        alarm: ScheduledAdhanAlarm,
    ): PendingIntent {
        val intent = Intent(context, AdhanAlarmReceiver::class.java).apply {
            action = AdhanAlarmReceiver.ACTION_FIRE_ADHAN
            putExtra(AdhanPlaybackService.EXTRA_NOTIF_ID, alarm.id)
            putExtra(AdhanPlaybackService.EXTRA_PRAYER_KEY, alarm.prayerKey)
            putExtra(AdhanPlaybackService.EXTRA_PRAYER_NAME_AR, alarm.prayerNameAr)
            putExtra(AdhanPlaybackService.EXTRA_VOICE_ID, alarm.voiceId)
            putExtra(AdhanPlaybackService.EXTRA_MODE, alarm.mode)
        }
        return PendingIntent.getBroadcast(
            context,
            alarm.id,
            intent,
            PendingIntent.FLAG_CANCEL_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun saveAlarms(context: Context, alarms: List<ScheduledAdhanAlarm>) {
        val arr = JSONArray()
        for (a in alarms) {
            val obj = JSONObject()
                .put("id", a.id)
                .put("triggerAtMillis", a.triggerAtMillis)
                .put("prayerKey", a.prayerKey)
                .put("prayerNameAr", a.prayerNameAr)
                .put("voiceId", a.voiceId)
                .put("mode", a.mode)
            arr.put(obj)
        }
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_ALARMS_JSON, arr.toString())
            .apply()
    }

    private fun loadAlarms(context: Context): List<ScheduledAdhanAlarm> {
        val raw = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getString(KEY_ALARMS_JSON, null) ?: return emptyList()
        return try {
            val arr = JSONArray(raw)
            val list = mutableListOf<ScheduledAdhanAlarm>()
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                list.add(
                    ScheduledAdhanAlarm(
                        id = obj.optInt("id"),
                        triggerAtMillis = obj.optLong("triggerAtMillis"),
                        prayerKey = obj.optString("prayerKey", "prayer"),
                        prayerNameAr = obj.optString("prayerNameAr", "الصلاة"),
                        voiceId = obj.optString("voiceId", "system"),
                        mode = obj.optString("mode", "adhan"),
                    )
                )
            }
            list
        } catch (_: Exception) {
            emptyList()
        }
    }
}
