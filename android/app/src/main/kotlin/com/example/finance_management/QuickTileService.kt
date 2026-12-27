package com.example.finance_management

import android.annotation.SuppressLint
import android.app.StatusBarManager
import android.content.ComponentName
import android.content.Context
import android.graphics.drawable.Icon
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService

/** «Записать трату» among the buttons in the shade, next to Wi-Fi. */
class QuickTileService : TileService() {

    override fun onStartListening() {
        super.onStartListening()
        qsTile?.apply {
            state = Tile.STATE_INACTIVE
            label = tr("Записать трату")
            updateTile()
        }
    }

    override fun onClick() {
        super.onClick()
        if (isLocked) unlockAndRun(::open) else open()
    }

    @SuppressLint("StartActivityAndCollapseDeprecated")
    private fun open() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startActivityAndCollapse(QuickRecordActivity.pending(this))
        } else {
            @Suppress("DEPRECATION")
            startActivityAndCollapse(QuickRecordActivity.intent(this))
        }
    }

    companion object {
        /** Asks the phone to put the button there. False when only the person can do it. */
        fun offer(context: Context, then: (Boolean) -> Unit) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return then(false)
            val bar = context.getSystemService(StatusBarManager::class.java) ?: return then(false)
            try {
                bar.requestAddTileService(
                    ComponentName(context, QuickTileService::class.java),
                    context.tr("Записать трату"),
                    Icon.createWithResource(context, R.drawable.ic_tile_record),
                    context.mainExecutor
                ) { code ->
                    then(
                        code == StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ADDED ||
                            code == StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ALREADY_ADDED
                    )
                }
            } catch (_: Exception) {
                then(false)
            }
        }
    }
}
