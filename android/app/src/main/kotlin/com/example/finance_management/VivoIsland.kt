package com.example.finance_management

import android.app.Notification
import android.content.Context
import android.graphics.drawable.Icon
import android.os.Build
import android.os.Bundle

/**
 * The island of vivo and iQOO, «原子岛», by the protocol of the maker:
 * https://dev.vivo.com.cn/documentCenter/doc/896. The phone lets in only the
 * apps vivo has approved (doc/894: the app is in its store, then a letter), and
 * leaves the rest as usual notifications. There is one island for all: the
 * latest event takes it for a while, and then the music is back.
 */
internal object VivoIsland {
    private const val N = "notification.superx"
    private const val I = "island.superx"

    val isHere: Boolean
        get() = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            (isVivo(Build.MANUFACTURER) || isVivo(Build.BRAND))

    fun isVivo(maker: String?) = maker.equals("vivo", ignoreCase = true) || maker.equals("iqoo", ignoreCase = true)

    /** The scene is agreed with vivo when it lets the app in; none of the public ones is about money. */
    private const val SCENE = "CRITICAL"

    /** In seconds, then the island goes back to what was there. */
    private const val SHOW_TIME = 10

    /** A question waits longer, as long as the notification itself stays in place. */
    private const val QUESTION_TIME = 24

    /** The card with a picture, two lines and one button. */
    private const val BASIC = 4

    fun attach(context: Context, notification: Notification, note: IslandNote, isUpdate: Boolean = false) {
        val icon = Icon.createWithResource(context, R.drawable.ic_stat_capybara)
        notification.extras.putAll(extras(note, icon, notification, isUpdate))
    }

    private fun extras(note: IslandNote, icon: Icon, notification: Notification, isUpdate: Boolean) = Bundle().apply {
        val open = notification.contentIntent
        // The first button of the notification: «Отменить», or the likeliest category.
        val button = notification.actions?.firstOrNull()
        val time = if (note.isAsked) QUESTION_TIME else SHOW_TIME
        putInt("$N.operation", if (isUpdate) 1 else 0)
        // A refusal must leave the usual notification.
        putBoolean("$N.showNotify", true)
        putInt("$N.template", BASIC)
        putString("$N.scene", SCENE)
        // The notifications and the status bar, not the lock screen: sums are private.
        putInt("$N.displays", 0x101)
        putBoolean("$N.sound", false)
        putBoolean("$N.dismissWhenKill", true)
        putParcelable("$N.clickResp", open)
        putBundle("$N.baseInfos", Bundle().apply {
            putParcelable("$N.baseInfos.icon", icon)
            // The maker asks to part the pieces of a line with this sign. The second line has no room for the shop.
            putCharSequence("$N.baseInfos.title", listOf(note.sum, note.title).filter { it.isNotEmpty() }.joinToString("｜"))
            putCharSequence("$N.baseInfos.content", note.detail)
            putInt("$N.baseInfos.subInfo", if (button == null) 1 else 2)
            putString("$N.baseInfos.subText", button?.title?.toString() ?: note.category?.name ?: note.title)
            button?.actionIntent?.let { putParcelable("$N.baseInfos.subInfoClickResp", it) }
        })
        putBundle("$N.infos", Bundle())
        putBundle("$N.shortInfos", Bundle().apply {
            putParcelable("$N.shortInfos.image", icon)
            putParcelable("$N.shortInfos.imageClickResp", open)
            putString("$N.shortInfos.describeShort", note.title)
            putString("$N.shortInfos.coreInfoShort", note.sum)
        })
        putBundle("$N.island", Bundle().apply {
            putInt("$I.leftTemplate", 1)
            putInt("$I.rightTemplate", 4)
            putInt("$I.template", BASIC)
            putInt("$I.showTime", time)
            // A tap opens the card, a tap on the card opens the app.
            putInt("$I.islandClick", 0)
            putParcelable("$I.clickResp", open)
            putBundle("$I.leftInfo", Bundle().apply { putParcelable("$I.leftInfo.icon", icon) })
            putBundle("$I.rightInfo", Bundle().apply { putCharSequence("$I.rightInfo.content", note.sum) })
        })
        // The phones without the island show this one.
        putBundle("$N.capsule", Bundle().apply {
            putInt("$N.capsule.state", 1)
            putParcelable("$N.capsule.icon", icon)
            putString("$N.capsule.content", note.sum)
            putInt("$N.capsule.showTime", time)
        })
    }
}
