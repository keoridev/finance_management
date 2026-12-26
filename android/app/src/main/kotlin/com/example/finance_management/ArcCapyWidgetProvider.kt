package com.example.finance_management

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.util.Log
import android.view.View
import android.widget.RemoteViews

/** A short money tip from the capybara, a new one every day (2x2). */
class ArcCapyWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        for (id in appWidgetIds) updateAppWidget(context, appWidgetManager, id)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) = updateAppWidget(context, appWidgetManager, appWidgetId)

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == ACTION_NEXT_TIP) {
            prefs(context).edit().putLong(KEY_TAPS, tapCount(context) + 1).apply()
            WidgetStore.forEachWidget(context, ArcCapyWidgetProvider::class.java, ::updateAppWidget)
        }
    }

    companion object {
        private const val TAG = "ArcCapyWidgetProvider"
        const val ACTION_NEXT_TIP = "com.example.finance_management.CYCLE_CAPY_PREDICTION"
        private const val KEY_TAPS = "capy_widget_tip_taps"

        // Keep in step with capybaraTips in lib/models/capybara_tips.dart
        val TIPS = arrayOf(
            "Подождите день перед крупной покупкой. Если завтра она всё ещё нужна — берите.",
            "Скидка 70% — это всё равно потраченные 30%.",
            "Записывайте трату сразу: вечером половина забудется.",
            "Отложите часть зарплаты в день зарплаты, а не в конце месяца.",
            "Проверьте подписки. Одну наверняка можно отключить.",
            "Список продуктов дома экономит больше, чем акции в магазине.",
            "Такси дважды в неделю — это уже отдельная статья бюджета.",
            "Небольшой запас на счёте спокойнее, чем новая вещь в шкафу.",
            "Сто сом в день — это 36 500 сом за год.",
            "Лимит на кафе работает, если смотреть на него до обеда, а не после."
        )

        private fun prefs(context: Context) =
            context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

        private fun tapCount(context: Context): Long = prefs(context).getLong(KEY_TAPS, 0L)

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
            val views = RemoteViews(context.packageName, R.layout.arc_capy_widget)
            val index = Math.floorMod(WidgetStore.dayNumber() + tapCount(context), TIPS.size.toLong()).toInt()
            views.setTextViewText(R.id.capy_widget_quote, context.tr(TIPS[index]))
            views.setTextViewText(R.id.capy_widget_btn_refresh, context.tr("Ещё"))

            views.setOnClickPendingIntent(R.id.capy_widget_root, WidgetStore.openApp(context, 20))
            views.setOnClickPendingIntent(
                R.id.capy_widget_btn_refresh,
                PendingIntent.getBroadcast(
                    context,
                    21,
                    Intent(context, ArcCapyWidgetProvider::class.java).setAction(ACTION_NEXT_TIP),
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
            )

            // Drop the secondary parts when the row is low
            views.setViewVisibility(R.id.capy_widget_image, if (height >= 135) View.VISIBLE else View.GONE)
            return views
        }
    }
}
