package com.humam.humam_app

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.os.Build
import android.os.SystemClock
import android.util.TypedValue
import android.widget.RemoteViews
import androidx.core.content.ContextCompat
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

class HumamWidgetProvider : HomeWidgetProvider() {
  override fun onUpdate(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetIds: IntArray,
      widgetData: SharedPreferences,
  ) {
    try {
      updateAllWidgets(context, appWidgetManager, appWidgetIds, widgetData)
    } catch (e: Exception) {
      android.util.Log.e("HumamWidgetProvider", "onUpdate failed", e)
    }
  }

  override fun onReceive(context: Context, intent: Intent) {
    super.onReceive(context, intent)
    try {
      when (intent.action) {
        AppWidgetManager.ACTION_APPWIDGET_UPDATE,
        ACTION_WIDGET_REFRESH,
        Intent.ACTION_TIME_CHANGED,
        Intent.ACTION_TIMEZONE_CHANGED,
        Intent.ACTION_DATE_CHANGED,
        Intent.ACTION_BOOT_COMPLETED,
        Intent.ACTION_MY_PACKAGE_REPLACED,
        Intent.ACTION_USER_PRESENT -> {
          val appWidgetManager = AppWidgetManager.getInstance(context)
          val thisAppWidget = ComponentName(context, HumamWidgetProvider::class.java)
          val appWidgetIds = appWidgetManager.getAppWidgetIds(thisAppWidget)
          val data = context.getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE)
          updateAllWidgets(context, appWidgetManager, appWidgetIds, data)
        }
      }
    } catch (e: Exception) {
      android.util.Log.e("HumamWidgetProvider", "onReceive failed", e)
    }
  }

  private fun updateAllWidgets(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetIds: IntArray,
      widgetData: SharedPreferences,
  ) {
    if (appWidgetIds.isEmpty()) return

    val cityName = widgetData.getString("city_name", null)?.takeIf { it.isNotBlank() } ?: "هُمَام"
    val hijriDate = widgetData.getString("hijri_date", null)?.takeIf { it.isNotBlank() } ?: "التاريخ الهجري"
    val ayahText = widgetData.getString("ayah_text", null)?.takeIf { it.isNotBlank() }
        ?: "﴿ أَلَا بِذِكْرِ اللَّهِ تَطْمَئِنُّ الْقُلُوبُ ﴾"
    val ayahRef = widgetData.getString("ayah_ref", null)?.takeIf { it.isNotBlank() }
        ?: "سورة الرعد · آية ٢٨"
    val dhikrText = widgetData.getString("dhikr_text", null)?.takeIf { it.isNotBlank() }
        ?: "أستغفر الله العظيم وأتوب إليه"

    val timeFajr = toArabicDigits(widgetData.getString("time_fajr", "٤:٥٢") ?: "٤:٥٢")
    val timeSunrise = toArabicDigits(widgetData.getString("time_sunrise", "٦:٢٣") ?: "٦:٢٣")
    val timeDuha = toArabicDigits(widgetData.getString("time_duha", "") ?: "")
    val timeDhuhr = toArabicDigits(widgetData.getString("time_dhuhr", "١١:٥١") ?: "١١:٥١")
    val timeAsr = toArabicDigits(widgetData.getString("time_asr", "٢:٣٩") ?: "٢:٣٩")
    val timeMaghrib = toArabicDigits(widgetData.getString("time_maghrib", "٥:١٩") ?: "٥:١٩")
    val timeIsha = toArabicDigits(widgetData.getString("time_isha", "٦:٤٥") ?: "٦:٤٥")

    val fajrMs = getLongOrInt(widgetData, "time_fajr_ms", 0L)
    val sunriseMs = getLongOrInt(widgetData, "time_sunrise_ms", 0L)
    val duhaMs = getLongOrInt(widgetData, "time_duha_ms", 0L).let {
      if (it > 0L) it else if (sunriseMs > 0L) sunriseMs + 15 * 60_000L else 0L
    }
    val dhuhrMs = getLongOrInt(widgetData, "time_dhuhr_ms", 0L)
    val asrMs = getLongOrInt(widgetData, "time_asr_ms", 0L)
    val maghribMs = getLongOrInt(widgetData, "time_maghrib_ms", 0L)
    val ishaMs = getLongOrInt(widgetData, "time_isha_ms", 0L)
    val tomorrowFajrMs = getLongOrInt(widgetData, "time_tomorrow_fajr_ms", 0L)

    val effectiveTimeDuha = timeDuha.ifBlank { formatClockTime(duhaMs).ifBlank { "٦:٣٨" } }

    val now = System.currentTimeMillis()
    var nextPrayerName = widgetData.getString("next_prayer_name", "الفجر") ?: "الفجر"
    var activeMoment = widgetData.getString("active_moment", "fajr") ?: "fajr"
    var nextTargetEpochMs = getLongOrInt(widgetData, "next_prayer_target_epoch", 0L)
    var isInIqamah = widgetData.getBoolean("is_in_iqamah", false)

    if (fajrMs > 0 && dhuhrMs > 0 && asrMs > 0 && maghribMs > 0 && ishaMs > 0) {
      val dayMs = 24 * 3600 * 1000L
      val shiftDays = if (now > ishaMs + dayMs) ((now - ishaMs) / dayMs) else 0L
      val shift = shiftDays * dayMs
      val f = fajrMs + shift
      val d = dhuhrMs + shift
      val a = asrMs + shift
      val m = maghribMs + shift
      val i = ishaMs + shift
      val tf = if (tomorrowFajrMs > now) tomorrowFajrMs else (f + dayMs)
      when {
        now < f -> { nextPrayerName = "الفجر"; activeMoment = "fajr"; nextTargetEpochMs = f; isInIqamah = false }
        now < d -> { nextPrayerName = "الظهر"; activeMoment = "dhuhr"; nextTargetEpochMs = d; isInIqamah = false }
        now < a -> { nextPrayerName = "العصر"; activeMoment = "asr"; nextTargetEpochMs = a; isInIqamah = false }
        now < m -> { nextPrayerName = "المغرب"; activeMoment = "maghrib"; nextTargetEpochMs = m; isInIqamah = false }
        now < i -> { nextPrayerName = "العشاء"; activeMoment = "isha"; nextTargetEpochMs = i; isInIqamah = false }
        else -> {
          nextPrayerName = "الفجر"
          activeMoment = "fajr"
          nextTargetEpochMs = tf
          isInIqamah = false
        }
      }
    }

    scheduleNextAlarm(context, nextTargetEpochMs)

    val activeLabelColor = ContextCompat.getColor(context, R.color.hw_active_label)
    val activeTimeColor = ContextCompat.getColor(context, R.color.hw_active_time)
    val inkColor = ContextCompat.getColor(context, R.color.hw_ink)
    val inkSoftColor = ContextCompat.getColor(context, R.color.hw_ink_soft)
    val activeBg = R.drawable.humam_widget_active_prayer_bg

    data class Slot(val key: String, val boxId: Int, val nameId: Int, val timeId: Int, val timeText: String)
    val slots = listOf(
        Slot("fajr", R.id.p_box_fajr, R.id.p_name_fajr, R.id.p_time_fajr, timeFajr),
        Slot("dhuhr", R.id.p_box_dhuhr, R.id.p_name_dhuhr, R.id.p_time_dhuhr, timeDhuhr),
        Slot("asr", R.id.p_box_asr, R.id.p_name_asr, R.id.p_time_asr, timeAsr),
        Slot("maghrib", R.id.p_box_maghrib, R.id.p_name_maghrib, R.id.p_time_maghrib, timeMaghrib),
        Slot("isha", R.id.p_box_isha, R.id.p_name_isha, R.id.p_time_isha, timeIsha),
    )

    appWidgetIds.forEach { widgetId ->
      val views = RemoteViews(context.packageName, R.layout.humam_widget).apply {
        setTextViewText(R.id.widget_city_name, cityName)
        setTextViewText(R.id.widget_hijri_date, hijriDate)
        setTextViewText(R.id.widget_hero_prayer_name, nextPrayerName)

        val remainingMs = nextTargetEpochMs - now
        if (remainingMs > 0) {
          val base = SystemClock.elapsedRealtime() + remainingMs
          val fmt = if (isInIqamah) "للإقامة %s" else "متبقي %s"
          setChronometer(R.id.widget_hero_countdown, base, fmt, true)
          setChronometerCountDown(R.id.widget_hero_countdown, true)
        } else {
          setChronometer(R.id.widget_hero_countdown, SystemClock.elapsedRealtime(), "حان الآن", false)
        }

        // خط واضح ومتوازن يناسب ارتفاع ٤×٢ دون قصّ أو تضخم
        val ayahSizeSp = when {
          ayahText.length <= 42 -> 13.8f
          ayahText.length <= 75 -> 12.6f
          ayahText.length <= 115 -> 11.6f
          else -> 10.6f
        }
        setTextViewTextSize(R.id.widget_ayah_text, TypedValue.COMPLEX_UNIT_SP, ayahSizeSp)
        setTextViewText(R.id.widget_ayah_text, ayahText)
        setTextViewText(R.id.widget_ayah_ref, ayahRef)

        val dhikrSizeSp = when {
          dhikrText.length <= 38 -> 11.8f
          dhikrText.length <= 70 -> 10.8f
          else -> 10.0f
        }
        setTextViewTextSize(R.id.widget_dhikr_text, TypedValue.COMPLEX_UNIT_SP, dhikrSizeSp)
        setTextViewText(R.id.widget_dhikr_text, dhikrText)

        for (slot in slots) {
          val isActive = slot.key == activeMoment
          setTextViewText(slot.timeId, slot.timeText)
          setInt(slot.boxId, "setBackgroundResource", if (isActive) activeBg else android.R.color.transparent)
          setTextColor(slot.nameId, if (isActive) activeLabelColor else inkSoftColor)
          setTextColor(slot.timeId, if (isActive) activeTimeColor else inkColor)
        }

        val pendingIntent = HomeWidgetLaunchIntent.getActivity(
            context,
            MainActivity::class.java,
            Uri.parse("humam://widget"),
        )
        setOnClickPendingIntent(R.id.widget_root, pendingIntent)
      }
      appWidgetManager.updateAppWidget(widgetId, views)
    }
  }

  private fun scheduleNextAlarm(context: Context, prayerTargetMs: Long) {
    val now = System.currentTimeMillis()
    val nextMidnightMs = Calendar.getInstance().apply {
      add(Calendar.DAY_OF_YEAR, 1)
      set(Calendar.HOUR_OF_DAY, 0)
      set(Calendar.MINUTE, 1)
      set(Calendar.SECOND, 0)
      set(Calendar.MILLISECOND, 0)
    }.timeInMillis
    val fallbackRefreshMs = now + 30 * 60_000L
    val candidates = buildList {
      if (prayerTargetMs > now + 1000L) add(prayerTargetMs + 1500L)
      add(nextMidnightMs)
      add(fallbackRefreshMs)
    }
    val triggerMs = candidates.minOrNull() ?: fallbackRefreshMs

    try {
      val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
      val intent = Intent(context, HumamWidgetProvider::class.java).apply {
        action = ACTION_WIDGET_REFRESH
      }
      val pendingIntent = PendingIntent.getBroadcast(
          context,
          9876,
          intent,
          PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
      )
      val canExact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarmManager.canScheduleExactAlarms()
      if (canExact) {
        alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerMs, pendingIntent)
      } else {
        alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerMs, pendingIntent)
      }
    } catch (e: Exception) {
      android.util.Log.e("HumamWidgetProvider", "scheduleNextAlarm failed", e)
    }
  }

  private fun getLongOrInt(prefs: SharedPreferences, key: String, defaultVal: Long): Long {
    return try {
      prefs.getLong(key, defaultVal)
    } catch (_: Exception) {
      try {
        prefs.getInt(key, defaultVal.toInt()).toLong()
      } catch (_: Exception) {
        defaultVal
      }
    }
  }

  private fun formatClockTime(epochMs: Long): String {
    if (epochMs <= 0L) return ""
    return try {
      toArabicDigits(SimpleDateFormat("h:mm", Locale.US).format(Date(epochMs)))
    } catch (_: Exception) {
      ""
    }
  }

  private fun toArabicDigits(input: String): String {
    val arabic = charArrayOf('٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩')
    val sb = StringBuilder(input.length)
    for (ch in input) {
      sb.append(if (ch in '0'..'9') arabic[ch - '0'] else ch)
    }
    return sb.toString()
  }

  companion object {
    const val ACTION_WIDGET_REFRESH = "com.humam.humam_app.HUMAM_WIDGET_REFRESH"
  }
}
