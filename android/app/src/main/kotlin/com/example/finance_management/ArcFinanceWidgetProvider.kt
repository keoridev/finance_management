package com.example.finance_management

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.os.Bundle
import android.util.Log
import android.view.View
import android.widget.RemoteViews

/** Balance with buttons for a new expense and a new income (4x2). */
class ArcFinanceWidgetProvider : AppWidgetProvider() {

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
        private const val TAG = "ArcFinanceWidgetProvider"
        const val ACTION_QUICK_EXPENSE = "com.example.finance_management.QUICK_EXPENSE"
        const val ACTION_QUICK_INCOME = "com.example.finance_management.QUICK_INCOME"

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
            val views = RemoteViews(context.packageName, R.layout.arc_finance_widget)
            views.setTextViewText(R.id.widget_balance_label, store.accountName)
            views.setTextViewText(R.id.widget_balance, store.balance)
            views.setTextViewText(R.id.widget_today_info, store.todaySpent)
            views.setTextViewText(R.id.widget_btn_expense, context.tr("Расход"))
            views.setTextViewText(R.id.widget_btn_income, context.tr("Доход"))

            views.setOnClickPendingIntent(R.id.widget_root, WidgetStore.openApp(context, 0))
            views.setOnClickPendingIntent(
                R.id.widget_btn_expense,
                WidgetStore.openApp(context, 1, "add_expense", ACTION_QUICK_EXPENSE)
            )
            views.setOnClickPendingIntent(
                R.id.widget_btn_income,
                WidgetStore.openApp(context, 2, "add_income", ACTION_QUICK_INCOME)
            )

            // Drop the secondary parts when the row is low
            views.setViewVisibility(R.id.widget_ornament, if (height >= 175) View.VISIBLE else View.GONE)
            views.setViewVisibility(R.id.widget_today_info, if (height >= 140) View.VISIBLE else View.GONE)
            views.setViewVisibility(R.id.widget_balance_label, if (height >= 110) View.VISIBLE else View.GONE)
            return views
        }
    }
}
