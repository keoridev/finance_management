package com.example.finance_management

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.os.Bundle
import android.util.Log
import android.view.View
import android.widget.RemoteViews

/** Four payments recorded with one tap (4x2). */
class ArcQuickWidgetProvider : AppWidgetProvider() {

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
        private const val TAG = "ArcQuickWidgetProvider"

        private class Button(
            val rootId: Int,
            val titleId: Int,
            val amountId: Int,
            val title: String,
            val amount: Double,
            val category: String
        )

        /** Shown until the user has payments of their own. */
        private val BUTTONS = listOf(
            Button(R.id.btn_quick_marshrutka, R.id.btn_quick_0_title, R.id.btn_quick_0_amount, "Маршрутка", 25.0, "cat_transport"),
            Button(R.id.btn_quick_coffee, R.id.btn_quick_1_title, R.id.btn_quick_1_amount, "Кофе", 150.0, "cat_restaurants"),
            Button(R.id.btn_quick_lunch, R.id.btn_quick_2_title, R.id.btn_quick_2_amount, "Обед", 350.0, "cat_restaurants"),
            Button(R.id.btn_quick_taxi, R.id.btn_quick_3_title, R.id.btn_quick_3_amount, "Такси", 180.0, "cat_transport")
        )

        private fun formatAmount(amount: Double): String =
            if (amount % 1.0 == 0.0) "${amount.toLong()} сом"
            else String.format(java.util.Locale.US, "%.2f", amount).replace('.', ',') + " сом"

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
            val views = RemoteViews(context.packageName, R.layout.arc_quick_widget)
            views.setTextViewText(R.id.quick_widget_balance, store.balance)
            views.setTextViewText(R.id.quick_widget_title, context.tr("Записать в один тап"))
            views.setTextViewText(R.id.btn_quick_custom, context.tr("Другая сумма"))
            views.setOnClickPendingIntent(R.id.quick_widget_root, WidgetStore.openApp(context, 10))
            views.setOnClickPendingIntent(
                R.id.btn_quick_custom,
                WidgetStore.openApp(context, 12, "add_expense")
            )

            BUTTONS.forEachIndexed { i, button ->
                val savedTitle = store.string("arc_widget_btn_${i}_title")
                val savedAmount = store.amount("arc_widget_btn_${i}_amount")
                val isSaved = savedTitle != null && savedAmount != null
                val title = if (isSaved) savedTitle!! else button.title
                val amount = if (isSaved) savedAmount!! else button.amount
                val category =
                    (if (isSaved) store.string("arc_widget_btn_${i}_cat") else null) ?: button.category

                views.setTextViewText(button.titleId, context.tr(title))
                views.setTextViewText(button.amountId, if (store.areSumsHidden) WidgetStore.HIDDEN_SUM else formatAmount(amount))
                views.setOnClickPendingIntent(
                    button.rootId,
                    WidgetStore.openApp(context, 100 + i, "shortcut_dynamic:$i:$title:$amount:$category")
                )
            }

            // Drop the secondary parts when the row is low
            views.setViewVisibility(R.id.quick_widget_balance, if (height >= 140) View.VISIBLE else View.GONE)
            return views
        }
    }
}
