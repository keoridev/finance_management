package com.example.finance_management

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.os.Bundle
import android.util.Log
import android.view.View
import android.widget.RemoteViews

/** The Winter Arc streak: last week and this week, a square a day (2x2). */
class ArcWinterWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        for (id in appWidgetIds) updateAppWidget(context, appWidgetManager, id)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) = updateAppWidget(context, appWidgetManager, appWidgetId)

    companion object {
        private const val TAG = "ArcWinterWidgetProvider"
        const val ACTION_WINTER_CHECKIN = "com.example.finance_management.WINTER_CHECKIN"

        private val DAY_HEADERS = intArrayOf(
            R.id.day_hdr_1, R.id.day_hdr_2, R.id.day_hdr_3, R.id.day_hdr_4,
            R.id.day_hdr_5, R.id.day_hdr_6, R.id.day_hdr_7
        )
        private val SQUARES = intArrayOf(
            R.id.sq_1, R.id.sq_2, R.id.sq_3, R.id.sq_4, R.id.sq_5, R.id.sq_6, R.id.sq_7,
            R.id.sq_8, R.id.sq_9, R.id.sq_10, R.id.sq_11, R.id.sq_12, R.id.sq_13, R.id.sq_14
        )

        private val DAY_NAMES = listOf("Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс")

        fun streakLabel(context: Context, days: Int): String =
            if (days <= 0) context.tr("Начните серию")
            else context.tr("{0} {1} подряд", days, context.tr(ArcDailyWidgetProvider.daysWord(days)))

        fun updateAppWidget(context: Context, appWidgetManager: AppWidgetManager, appWidgetId: Int) {
            try {
                appWidgetManager.updateAppWidget(appWidgetId, buildViews(context, WidgetStore.heightDp(appWidgetManager, appWidgetId)))
            } catch (t: Throwable) {
                Log.e(TAG, "Failed to update widget $appWidgetId", t)
            }
        }

        /** [height] is the height of the widget on the screen, in dp. */
        fun buildViews(context: Context, height: Int): RemoteViews {
            val store = WidgetStore(context)
            val views = RemoteViews(context.packageName, R.layout.arc_winter_widget)
            val today = WidgetStore.dayNumber()
            val weekday = WidgetStore.weekday(today)

            views.setTextViewText(R.id.winter_widget_streak_text, streakLabel(context, store.streak))
            views.setTextViewText(
                R.id.winter_widget_btn_checkin,
                context.tr(if (store.isCheckedToday) "День отмечен" else "Отметить день")
            )
            views.setInt(
                R.id.winter_widget_btn_checkin,
                "setBackgroundResource",
                if (store.isCheckedToday) R.drawable.widget_btn_quick_tile else R.drawable.widget_btn_honey
            )
            views.setTextColor(
                R.id.winter_widget_btn_checkin,
                context.getColor(if (store.isCheckedToday) R.color.arc_text_muted else R.color.arc_ground)
            )

            DAY_HEADERS.forEachIndexed { i, id ->
                views.setTextViewText(id, context.tr(DAY_NAMES[i]))
                views.setTextColor(
                    id,
                    context.getColor(if (i == weekday) R.color.arc_honey else R.color.arc_text_muted)
                )
            }

            // Two weeks of squares; the second row is the current week
            SQUARES.forEachIndexed { i, id ->
                val daysAgo = 7 + weekday - i
                views.setInt(
                    id,
                    "setBackgroundResource",
                    when {
                        daysAgo >= 0 && store.isStreakDay(daysAgo) ->
                            if (daysAgo == 0) R.drawable.widget_square_today_done else R.drawable.widget_square_done
                        daysAgo == 0 -> R.drawable.widget_square_today_pending
                        else -> R.drawable.widget_square_empty
                    }
                )
            }

            views.setOnClickPendingIntent(R.id.winter_widget_root, WidgetStore.openApp(context, 40))
            views.setOnClickPendingIntent(
                R.id.winter_widget_btn_checkin,
                if (store.isCheckedToday) WidgetStore.openApp(context, 40)
                else WidgetStore.openApp(context, 41, "winter_checkin", ACTION_WINTER_CHECKIN)
            )

            // Drop the secondary parts when the row is low
            views.setViewVisibility(R.id.winter_widget_caption, if (height >= 175) View.VISIBLE else View.GONE)
            views.setViewVisibility(R.id.winter_widget_btn_checkin, if (height >= 125) View.VISIBLE else View.GONE)
            return views
        }
    }
}
