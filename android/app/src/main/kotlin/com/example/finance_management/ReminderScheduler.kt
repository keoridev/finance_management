package com.example.finance_management

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

/**
 * Repeating reminders. Android drops alarms on reboot and an alarm that may fire in Doze
 * mode is one-shot, so reminders are stored here and re-armed after every firing and boot.
 */
object ReminderScheduler {
    private const val PREFS_NAME = "arc_reminders"
    private const val FIRST_HOUR = 9
    private const val LAST_HOUR = 22

    data class Reminder(
        val id: Int,
        val title: String,
        val body: String,
        /** Hour of a daily reminder, null for an hourly one. */
        val hour: Int?,
        /** Do not disturb the user who has already checked in today. */
        val skipIfWinterChecked: Boolean,
        /** The moment of a reminder that comes once, null for a repeating one. */
        val at: Long? = null,
        /** What the app opens with after a tap. */
        val action: String? = null,
        /** «Ничего не забыли записать?» can be answered in the notification. */
        val canReply: Boolean = false
    )

    fun schedule(context: Context, reminder: Reminder) {
        val json = JSONObject()
            .put("title", reminder.title)
            .put("body", reminder.body)
            .put("skipIfWinterChecked", reminder.skipIfWinterChecked)
        if (reminder.hour != null) json.put("hour", reminder.hour)
        if (reminder.at != null) json.put("at", reminder.at)
        if (reminder.action != null) json.put("action", reminder.action)
        if (reminder.canReply) json.put("canReply", true)
        prefs(context).edit().putString(reminder.id.toString(), json.toString()).apply()
        arm(context, reminder)
    }

    fun cancel(context: Context, id: Int) {
        prefs(context).edit().remove(id.toString()).apply()
        alarmManager(context).cancel(alarmIntent(context, id))
    }

    fun rescheduleAll(context: Context) {
        prefs(context).all.keys
            .mapNotNull { it.toIntOrNull() }
            .mapNotNull { find(context, it) }
            .forEach { arm(context, it) }
    }

    fun find(context: Context, id: Int): Reminder? {
        val raw = prefs(context).getString(id.toString(), null) ?: return null
        return try {
            val json = JSONObject(raw)
            Reminder(
                id = id,
                title = json.getString("title"),
                body = json.getString("body"),
                hour = if (json.has("hour")) json.getInt("hour") else null,
                skipIfWinterChecked = json.optBoolean("skipIfWinterChecked"),
                at = if (json.has("at")) json.getLong("at") else null,
                action = if (json.has("action")) json.getString("action") else null,
                canReply = json.optBoolean("canReply")
            )
        } catch (_: Exception) {
            null
        }
    }

    fun arm(context: Context, reminder: Reminder) {
        // A few minutes of delay do not matter here, so exact alarms are not needed.
        alarmManager(context).setAndAllowWhileIdle(
            AlarmManager.RTC_WAKEUP,
            // One that was missed while the phone was off comes at once.
            reminder.at ?: nextTrigger(reminder.hour, Calendar.getInstance()),
            alarmIntent(context, reminder.id)
        )
    }

    fun isWinterCheckedToday(context: Context): Boolean {
        val lastCheckIn = context
            .getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            .getString("flutter.arc_winter_last_checkin_v1", null) ?: return false
        return lastCheckIn.startsWith(SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date()))
    }

    private fun nextTrigger(hour: Int?, now: Calendar): Long {
        val next = (now.clone() as Calendar).apply {
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        if (hour != null) {
            next.set(Calendar.HOUR_OF_DAY, hour)
            if (!next.after(now)) next.add(Calendar.DAY_OF_YEAR, 1)
            return next.timeInMillis
        }

        next.add(Calendar.HOUR_OF_DAY, 1)
        while (next.get(Calendar.HOUR_OF_DAY) !in FIRST_HOUR..LAST_HOUR) {
            next.add(Calendar.HOUR_OF_DAY, 1)
        }
        return next.timeInMillis
    }

    private fun alarmIntent(context: Context, id: Int): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            id,
            Intent(context, AlarmReceiver::class.java).putExtra("id", id),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

    private fun alarmManager(context: Context) =
        context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
}
