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
            views.setTextViewText(R.id.widget_daily_title, context.tr("Можно в день"))
            views.setTextViewText(
                R.id.widget_daily_amount,
                if (days == null) "—" else if (store.areSumsHidden) WidgetStore.HIDDEN_SUM else String.format(Locale.forLanguageTag("ru"), "%,d сом", store.perDay)
            )
            views.setTextViewText(
                R.id.widget_daily_subtitle,
                if (days != null && days > 1 && store.perDay > 0L) {
                    context.tr(if (isToSalary) "До зарплаты {0}" else "До конца месяца {0}", daysLabel(context, days))
                } else context.tr(when {
                    days == null -> "Откройте ARC, чтобы посчитать"
                    store.perDay == 0L -> if (isToSalary) "Свободных денег до зарплаты нет" else "Свободных денег до конца месяца нет"
                    isToSalary -> "Зарплата завтра"
                    else -> "Последний день месяца"
                })
            )
            views.setOnClickPendingIntent(R.id.widget_daily_root, WidgetStore.openApp(context, 60))
            views.setViewVisibility(R.id.widget_ornament, if (height >= 130) View.VISIBLE else View.GONE)
            return views
        }

        fun daysLabel(context: Context, days: Int): String = "$days\u00A0${context.tr(daysWord(days))}"

        fun daysWord(days: Int): String = when {
            days % 100 in 11..14 -> "дней"
            days % 10 == 1 -> "день"
            days % 10 in 2..4 -> "дня"
            else -> "дней"
        }
    }
}
