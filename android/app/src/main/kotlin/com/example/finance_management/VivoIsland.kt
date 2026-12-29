package com.example.finance_management

import android.app.Notification
import android.content.Context
import android.graphics.drawable.Icon
import android.os.Build
import android.os.Bundle

/**
 * The island of vivo and iQOO, «原子岛». The maker has no public description of
 * it; these are the fields its own apps put into their notifications. The app
 * sends them under its own name, and the phone decides whether to show it: many
 * versions of OriginOS let in only the apps of their list.
 */
internal object VivoIsland {
    private const val N = "notification.superx"
    private const val I = "island.superx"

    val isHere: Boolean
        get() = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            (isVivo(Build.MANUFACTURER) || isVivo(Build.BRAND))

    fun isVivo(maker: String?) = maker.equals("vivo", ignoreCase = true) || maker.equals("iqoo", ignoreCase = true)

    fun attach(context: Context, notification: Notification, note: IslandNote) {
        notification.extras.putAll(extras(note, Icon.createWithResource(context, R.drawable.ic_stat_capybara), notification))
    }

    private fun extras(note: IslandNote, icon: Icon, notification: Notification) = Bundle().apply {
        val open = notification.contentIntent
        putInt("$N.operation", 0)
        putBoolean("$N.showNotify", true)
        putBoolean("$N.islandNotify", true)
        putInt("$N.template", 4)
        // Something to look at now.
        putString("$N.scene", "CRITICAL")
        putInt("$N.changedRecord", 0)
        putBoolean("$N.sound", false)
        putBoolean("$N.dismissWhenKill", true)
        putParcelable("$N.clickResp", open)
        putBundle("$N.baseInfos", Bundle().apply {
            putParcelable("$N.baseInfos.icon", icon)
            putCharSequence("$N.baseInfos.title", note.sum)
            putCharSequence("$N.baseInfos.content", note.title)
            putString("$N.baseInfos.subText", note.detail)
        })
        putBundle("$N.shortInfos", Bundle().apply {
            putParcelable("$N.shortInfos.image", icon)
            putString("$N.shortInfos.describeShort", note.title)
            putString("$N.shortInfos.coreInfoShort", note.sum)
        })
        putBundle("$N.island", Bundle().apply {
            putInt("$I.leftTemplate", 1)
            putInt("$I.rightTemplate", 4)
            putInt("$I.showTime", 10)
            putInt("$I.islandClick", 0)
            putParcelable("$I.clickResp", open)
            putBundle("$I.leftInfo", Bundle().apply {
                putParcelable("$I.leftInfo.icon", icon)
                putCharSequence("$I.leftInfo.content", note.title)
            })
            putBundle("$I.rightInfo", Bundle().apply { putCharSequence("$I.rightInfo.content", note.sum) })
        })
        putBundle("$N.capsule", Bundle().apply {
            putInt("$N.capsule.state", 1)
            putParcelable("$N.capsule.icon", icon)
            putString("$N.capsule.content", note.sum)
        })
    }
}
