package com.example.finance_management.wear

import android.app.PendingIntent
import android.content.Intent
import android.graphics.drawable.Icon
import androidx.wear.watchface.complications.data.ComplicationData
import androidx.wear.watchface.complications.data.ComplicationText
import androidx.wear.watchface.complications.data.ComplicationType
import androidx.wear.watchface.complications.data.LongTextComplicationData
import androidx.wear.watchface.complications.data.MonochromaticImage
import androidx.wear.watchface.complications.data.PlainComplicationText
import androidx.wear.watchface.complications.data.RangedValueComplicationData
import androidx.wear.watchface.complications.data.ShortTextComplicationData
import androidx.wear.watchface.complications.datasource.ComplicationDataSourceService
import androidx.wear.watchface.complications.datasource.ComplicationRequest

/** The sum for a day on the watch face. */
class BudgetComplication : ComplicationDataSourceService() {

    override fun onComplicationRequest(request: ComplicationRequest, listener: ComplicationRequestListener) =
        listener.onComplicationData(build(request.complicationType, Budget.load(this)))

    override fun getPreviewData(type: ComplicationType): ComplicationData? = build(
        type,
        Budget(24_800, Budget.dayNumber() + 19, isToSalary = true, isHidden = false, isKyrgyz = false, buttons = emptyList())
    )

    private fun build(type: ComplicationType, budget: Budget): ComplicationData? {
        val short = text(budget.short())
        val about = text("${budget.say("Можно в день")}: ${budget.sum(budget.perDay().toDouble())}")
        val icon = MonochromaticImage.Builder(Icon.createWithResource(this, R.drawable.ic_horns)).build()
        val open = PendingIntent.getActivity(
            this, 1, Intent(this, WatchActivity::class.java), PendingIntent.FLAG_IMMUTABLE
        )
        return when (type) {
            ComplicationType.SHORT_TEXT ->
                ShortTextComplicationData.Builder(short, about).setMonochromaticImage(icon).setTapAction(open).build()
            // The ring is the days until the salary, as in the app of the watch.
            ComplicationType.RANGED_VALUE ->
                RangedValueComplicationData.Builder((budget.daysLeft() ?: 0).toFloat(), 0f, Budget.MOST_DAYS.toFloat(), about)
                    .setText(short).setMonochromaticImage(icon).setTapAction(open).build()
            ComplicationType.LONG_TEXT ->
                LongTextComplicationData.Builder(about, about).setMonochromaticImage(icon).setTapAction(open).build()
            else -> null
        }
    }

    private fun text(value: String): ComplicationText = PlainComplicationText.Builder(value).build()
}
