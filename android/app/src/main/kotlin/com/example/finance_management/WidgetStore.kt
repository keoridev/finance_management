package com.example.finance_management

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import java.util.TimeZone

/** What the app last told the widgets, corrected for the days that passed since. */
class WidgetStore(private val context: Context, private val today: Long = dayNumber()) {

    private val prefs: SharedPreferences =
        context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

    val balance: String get() = if (areSumsHidden) HIDDEN_SUM else string("arc_widget_balance_display") ?: "0 сом"

    val accountName: String get() = string("arc_widget_account_name") ?: context.tr("Общий баланс")

    /** The app may not have been opened today: yesterday's spending is not today's. */
    val todaySpent: String
        get() = string("arc_widget_today_spent")?.takeIf { long(KEY_DAY, today) == today }
            ?.let { if (areSumsHidden) it.replace(Regex("\\d[\\d\\s,]*(?=\\s)"), "***") else it }
            ?: context.tr("Сегодня без трат")

    val streak: Int get() = long("arc_widget_winter_streak", 0L).toInt().coerceAtLeast(0)

    val isCheckedToday: Boolean get() = lastCheckIn == today

    private val lastCheckIn: Long
        get() {
            val saved = long(KEY_LAST_CHECK_IN, -1L)
            if (saved >= 0) return saved
            // Data written before the date was stored
            return if (boolean("arc_widget_winter_checked")) today else -1L
        }

    /** With today; null when the counted days are over. */
    val daysLeft: Int?
        get() = (long(KEY_UNTIL, -1L) - today + 1).takeIf { it in 1..31 }?.toInt()

    /** Whether the days are left to the salary, not to the end of the month. */
    val isToSalary: Boolean get() = boolean(KEY_TO_SALARY)

    /** The sums are hidden with the eye in the app. */
    val areSumsHidden: Boolean = context.areSumsHidden()

    /** Counted from today's date: right also on days when the app is not opened. */
    val perDay: Long
        get() = daysLeft?.let { long(KEY_FREE, 0L).coerceAtLeast(0) / it } ?: 0

    /** Whether the day [daysAgo] days before today belongs to the current streak. */
    fun isStreakDay(daysAgo: Int): Boolean {
        val last = lastCheckIn
        return last >= 0 && today - daysAgo in (last - streak + 1)..last
    }

    fun string(key: String): String? =
        (prefs.all["flutter.$key"] as? String ?: prefs.all[key] as? String)
            ?.takeIf { it.isNotEmpty() }

    fun amount(key: String): Double? =
        (prefs.all["flutter.$key"] as? Number ?: prefs.all[key] as? Number)
            ?.toDouble()?.takeIf { it > 0 }

    private fun long(key: String, default: Long): Long =
        (prefs.all["flutter.$key"] as? Number ?: prefs.all[key] as? Number)?.toLong() ?: default

    private fun boolean(key: String): Boolean =
        prefs.all["flutter.$key"] as? Boolean ?: prefs.all[key] as? Boolean ?: false

    companion object {
        /** As in CurrencyFormatter.shown. */
        const val HIDDEN_SUM = "*** сом"
        const val KEY_DAY = "arc_widget_day"
        const val KEY_FREE = "arc_widget_free"
        const val KEY_UNTIL = "arc_widget_until"
        const val KEY_TO_SALARY = "arc_widget_to_salary"
        const val KEY_LAST_CHECK_IN = "arc_widget_last_check_in_day"

        private const val DAY_MS = 24 * 60 * 60 * 1000L

        /** Number of the local calendar day. 1970-01-01 (day 0) was a Thursday. */
        fun dayNumber(millis: Long = System.currentTimeMillis()): Long =
            Math.floorDiv(millis + TimeZone.getDefault().getOffset(millis), DAY_MS)

        /** Monday is 0. */
        fun weekday(day: Long): Int = Math.floorMod(day + 3, 7L).toInt()

        /** Opens the app, on the [quickAction] screen when there is one. */
        fun openApp(
            context: Context,
            requestCode: Int,
            quickAction: String? = null,
            intentAction: String? = null
        ): PendingIntent {
            val intent = Intent(context, MainActivity::class.java).apply {
                action = intentAction
                quickAction?.let { putExtra("quick_action", it) }
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            return PendingIntent.getActivity(
                context,
                requestCode,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        }

        /** Height in portrait; launchers that do not tell it get the full layout. */
        fun heightDp(manager: AppWidgetManager, id: Int): Int =
            manager.getAppWidgetOptions(id)
                .getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0)
                .takeIf { it > 0 } ?: 200

        fun <T : AppWidgetProvider> forEachWidget(
            context: Context,
            provider: Class<T>,
            update: (Context, AppWidgetManager, Int) -> Unit
        ) {
            val manager = AppWidgetManager.getInstance(context)
            for (id in manager.getAppWidgetIds(ComponentName(context, provider))) {
                update(context, manager, id)
            }
        }

        fun updateAll(context: Context) {
            forEachWidget(context, ArcFinanceWidgetProvider::class.java, ArcFinanceWidgetProvider::updateAppWidget)
            forEachWidget(context, ArcMiniWidgetProvider::class.java, ArcMiniWidgetProvider::updateAppWidget)
            forEachWidget(context, ArcDailyWidgetProvider::class.java, ArcDailyWidgetProvider::updateAppWidget)
            forEachWidget(context, ArcQuickWidgetProvider::class.java, ArcQuickWidgetProvider::updateAppWidget)
            forEachWidget(context, ArcWinterWidgetProvider::class.java, ArcWinterWidgetProvider::updateAppWidget)
            forEachWidget(context, ArcCapyWidgetProvider::class.java, ArcCapyWidgetProvider::updateAppWidget)
        }
    }
}
