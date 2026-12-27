package com.example.finance_management.wear

import androidx.wear.protolayout.ActionBuilders
import androidx.wear.protolayout.ColorBuilders.argb
import androidx.wear.protolayout.DimensionBuilders.dp
import androidx.wear.protolayout.DimensionBuilders.expand
import androidx.wear.protolayout.DimensionBuilders.sp
import androidx.wear.protolayout.LayoutElementBuilders as L
import androidx.wear.protolayout.ModifiersBuilders as M
import androidx.wear.protolayout.ResourceBuilders
import androidx.wear.protolayout.TimelineBuilders.Timeline
import androidx.wear.tiles.RequestBuilders
import androidx.wear.tiles.TileBuilders.Tile
import androidx.wear.tiles.TileService
import com.google.common.util.concurrent.Futures
import com.google.common.util.concurrent.ListenableFuture

/** A swipe from the watch face: the sum for a day and a button that listens. */
class BudgetTile : TileService() {

    override fun onTileRequest(request: RequestBuilders.TileRequest): ListenableFuture<Tile> {
        val now = System.currentTimeMillis()
        val midnight = (Budget.dayNumber(now) + 1) * DAY_MS - java.util.TimeZone.getDefault().getOffset(now)
        return Futures.immediateFuture(
            Tile.Builder()
                .setResourcesVersion("1")
                .setFreshnessIntervalMillis((midnight - now).coerceIn(60_000, DAY_MS))
                .setTileTimeline(Timeline.fromLayoutElement(layout(Budget.load(this))))
                .build()
        )
    }

    override fun onTileResourcesRequest(
        request: RequestBuilders.ResourcesRequest
    ): ListenableFuture<ResourceBuilders.Resources> = Futures.immediateFuture(
        ResourceBuilders.Resources.Builder().setVersion("1")
            .addIdToImageMapping("horns", image(R.drawable.ic_horns))
            .addIdToImageMapping("mic", image(R.drawable.ic_mic))
            .build()
    )

    private fun image(id: Int) = ResourceBuilders.ImageResource.Builder()
        .setAndroidResourceByResId(ResourceBuilders.AndroidImageResourceByResId.Builder().setResourceId(id).build())
        .build()

    private fun layout(budget: Budget): L.LayoutElement {
        val isKnown = budget.daysLeft() != null
        val column = L.Column.Builder().addContent(picture("horns", 26f, Ink.HONEY)).addContent(space(6f))
        if (isKnown) {
            column.addContent(text(budget.say("Можно в день"), 13f, Ink.MUTED))
                .addContent(text(budget.sum(budget.perDay().toDouble()), 28f, WHITE, isBold = true))
                .addContent(text(budget.untilWhen(), 12f, Ink.MUTED))
        } else {
            column.addContent(text(budget.say("Откройте ARC Finance на телефоне"), 15f, WHITE))
        }
        column.addContent(space(10f)).addContent(micButton(budget.say("Сказать")))
        return L.Box.Builder().setWidth(expand()).setHeight(expand())
            .setModifiers(M.Modifiers.Builder().setClickable(opens(isListening = false)).build())
            .addContent(column.build()).build()
    }

    private fun micButton(about: String) = L.Box.Builder().setWidth(dp(48f)).setHeight(dp(48f))
        .setModifiers(
            M.Modifiers.Builder()
                .setBackground(
                    M.Background.Builder().setColor(argb(Ink.HONEY))
                        .setCorner(M.Corner.Builder().setRadius(dp(24f)).build()).build()
                )
                .setClickable(opens(isListening = true))
                .setSemantics(
                    M.Semantics.Builder().setContentDescription(
                        androidx.wear.protolayout.TypeBuilders.StringProp.Builder(about).build()
                    ).build()
                )
                .build()
        )
        .addContent(picture("mic", 24f, Ink.GROUND)).build()

    private fun picture(id: String, size: Float, ink: Int) = L.Image.Builder().setResourceId(id)
        .setWidth(dp(size)).setHeight(dp(size))
        .setColorFilter(L.ColorFilter.Builder().setTint(argb(ink)).build()).build()

    private fun text(value: String, size: Float, ink: Int, isBold: Boolean = false) = L.Text.Builder()
        .setText(value).setMaxLines(2)
        .setFontStyle(
            L.FontStyle.Builder().setSize(sp(size)).setColor(argb(ink))
                .setWeight(if (isBold) L.FONT_WEIGHT_BOLD else L.FONT_WEIGHT_MEDIUM).build()
        ).build()

    private fun space(height: Float) = L.Spacer.Builder().setHeight(dp(height)).build()

    private fun opens(isListening: Boolean) = M.Clickable.Builder().setId(if (isListening) "listen" else "open")
        .setOnClick(
            ActionBuilders.LaunchAction.Builder().setAndroidActivity(
                ActionBuilders.AndroidActivity.Builder()
                    .setPackageName(packageName)
                    .setClassName(WatchActivity::class.java.name)
                    .addKeyToExtraMapping(
                        WatchActivity.EXTRA_LISTEN,
                        ActionBuilders.AndroidBooleanExtra.Builder().setValue(isListening).build()
                    ).build()
            ).build()
        ).build()

    private companion object {
        const val DAY_MS = 24 * 60 * 60 * 1000L
        const val WHITE = 0xFFFFFFFF.toInt()
    }
}
