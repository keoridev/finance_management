package com.example.finance_management

import android.app.Notification
import android.content.Context
import android.graphics.Rect
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.AudioPlaybackConfiguration
import android.os.Build
import android.view.accessibility.AccessibilityWindowInfo
import kotlin.math.abs

/**
 * Whether the island of the phone itself stands at the camera now: with music,
 * a call, the way. No phone tells it to apps, so it is judged by what makes the
 * island come up. Then ours goes under it. Only the kind of a notification is
 * looked at, not its words, and nothing is kept.
 */
internal object PhoneIsland {
    private val makers = setOf(
        "vivo", "iqoo", "xiaomi", "redmi", "poco", "oppo", "oneplus", "realme", "honor", "huawei", "tecno", "infinix", "itel"
    )
    private val kinds = setOf(
        Notification.CATEGORY_CALL, Notification.CATEGORY_NAVIGATION, "stopwatch"
    )
    private val fields = listOf("notification.superx.island", "miui.focus.param")

    /** The phones that put music and calls around the camera in the middle. */
    fun hasOne(maker: String?, brand: String?) = maker?.lowercase() in makers || brand?.lowercase() in makers

    /** What takes the place, or null when it is free. */
    fun reason(context: Context, screenWidth: Int, statusBar: Int, lens: Int): String? {
        if (window(screenWidth, statusBar, lens) != null) return "window"
        if (!hasOne(Build.MANUFACTURER, Build.BRAND)) return null
        val audio = context.applicationContext.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        return when {
            audio.mode != AudioManager.MODE_NORMAL -> "call"
            audio.isMusicActive || Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                isPlaying(audio.activePlaybackConfigurations) -> "music"
            isNotified(context) -> "notification"
            else -> null
        }
    }

    fun isPlaying(sounds: List<AudioPlaybackConfiguration>?) = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
        sounds.orEmpty().any { it.audioAttributes.usage == AudioAttributes.USAGE_MEDIA }

    /** The lower edge of the island: of its window, if the phone shows it to the service, or by the camera. */
    fun edge(screenWidth: Int, statusBar: Int, hole: CameraHole?, density: Float): Int = maxOf(
        window(screenWidth, statusBar, hole?.width ?: 0)?.bottom ?: 0,
        statusBar,
        // The islands of the makers are up to 36 dp high.
        ((hole?.centerY ?: (statusBar / 2f)) + 18 * density).toInt()
    )

    private fun window(screenWidth: Int, statusBar: Int, lens: Int): Rect? = systemWindows()
        .firstOrNull { isIsland(it, screenWidth, statusBar, lens) }

    fun systemWindows(): List<Rect> = runCatching {
        MBankScreenAccessibilityService.instance?.windows.orEmpty()
            .filter { it.type == AccessibilityWindowInfo.TYPE_SYSTEM }
            .map { Rect().also(it::getBoundsInScreen) }
    }.getOrDefault(emptyList())

    /** A narrow window in the middle of the upper edge, wider than a cover for the camera. */
    fun isIsland(box: Rect, screenWidth: Int, statusBar: Int, lens: Int) =
        !box.isEmpty && box.top < statusBar && box.bottom < statusBar * 2 &&
            box.width() > maxOf(lens * 2, screenWidth / 6) && box.width() < screenWidth * 0.8f &&
            abs(box.exactCenterX() - screenWidth / 2f) < screenWidth * 0.06f

    private fun isNotified(context: Context) = runCatching {
        MBankNotificationListenerService.instance?.activeNotifications.orEmpty()
            .any { it.packageName != context.packageName && isShownThere(it.notification) }
    }.getOrDefault(false)

    fun isShownThere(notification: Notification): Boolean {
        if (notification.flags and Notification.FLAG_ONGOING_EVENT == 0) return false
        if (notification.category in kinds) return true
        if (Build.VERSION.SDK_INT >= 36 && notification.flags and Notification.FLAG_PROMOTED_ONGOING != 0) return true
        return fields.any { notification.extras?.containsKey(it) == true }
    }
}
