package com.example.finance_management

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.os.Bundle
import android.util.Log
import android.view.View
import android.widget.RemoteViews
import java.util.Locale

/** How much can be spent a day until the salary or the end of the month (2x2). */
class ArcDailyWidgetProvider : AppWidgetProvider() {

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
        private const val TAG = "ArcDailyWidgetProvider"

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
            val views = RemoteViews(context.packageName, R.layout.arc_daily_widget)
            val days = store.daysLeft
            val isToSalary = store.isToSalary
            views.setTextViewText(
                R.id.widget_daily_amount,
                if (days == null) "—" else String.format(Locale.forLanguageTag("ru"), "%,d сом", store.perDay)
            )
            views.setTextViewText(
                R.id.widget_daily_subtitle,
                when {
                    days == null -> "Откройте ARC, чтобы посчитать"
                    store.perDay == 0L -> if (isToSalary) "Свободных денег до зарплаты нет" else "Свободных денег до конца месяца нет"
                    days == 1 -> if (isToSalary) "Зарплата завтра" else "Последний день месяца"
                    else -> "${if (isToSalary) "До зарплаты" else "До конца месяца"} ${daysLabel(days)}"
                }
            )
            views.setOnClickPendingIntent(R.id.widget_daily_root, WidgetStore.openApp(context, 60))
            views.setViewVisibility(R.id.widget_ornament, if (height >= 130) View.VISIBLE else View.GONE)
            return views
        }

        fun daysLabel(days: Int): String = when {
            days % 100 in 11..14 -> "$days\u00A0дней"
            days % 10 == 1 -> "$days\u00A0день"
            days % 10 in 2..4 -> "$days\u00A0дня"
            else -> "$days\u00A0дней"
        }
    }
}
