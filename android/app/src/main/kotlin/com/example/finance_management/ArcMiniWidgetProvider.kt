package com.example.finance_management

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.os.Bundle
import android.util.Log
import android.view.View
import android.widget.RemoteViews

/** Balance with a button for a new expense (2x2). */
class ArcMiniWidgetProvider : AppWidgetProvider() {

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
        private const val TAG = "ArcMiniWidgetProvider"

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
            val views = RemoteViews(context.packageName, R.layout.arc_mini_widget)
            views.setTextViewText(R.id.widget_mini_balance_label, store.accountName)
            views.setTextViewText(R.id.widget_mini_balance, store.balance)
            views.setTextViewText(R.id.widget_mini_subtitle, store.todaySpent)
            views.setTextViewText(R.id.widget_mini_btn_expense, context.tr("Добавить расход"))

            views.setOnClickPendingIntent(R.id.widget_mini_root, WidgetStore.openApp(context, 30))
            views.setOnClickPendingIntent(
                R.id.widget_mini_btn_expense,
                WidgetStore.openApp(context, 31, "add_expense", ArcFinanceWidgetProvider.ACTION_QUICK_EXPENSE)
            )

            // Drop the secondary parts when the row is low
            views.setViewVisibility(R.id.widget_ornament, if (height >= 175) View.VISIBLE else View.GONE)
            views.setViewVisibility(R.id.widget_mini_subtitle, if (height >= 140) View.VISIBLE else View.GONE)
            views.setViewVisibility(R.id.widget_mini_balance_label, if (height >= 110) View.VISIBLE else View.GONE)
            return views
        }
    }
}
