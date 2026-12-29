package com.example.finance_management

import kotlin.math.abs

/** The hole for the camera, in pixels of the screen. */
data class CameraHole(val left: Int, val top: Int, val right: Int, val bottom: Int) {
    val width get() = right - left
    val height get() = bottom - top
    val centerX get() = (left + right) / 2f

    /** The phone tells the box up to the edge of the screen, the lens is at its lower end. */
    val centerY get() = if (height > width) bottom - width / 2f else (top + bottom) / 2f
}

/**
 * Where the island stands: around the camera when it is in the middle of the
 * upper edge, otherwise in the middle of the status bar. All in pixels.
 */
class IslandShape(
    val centerX: Float,
    val top: Int,
    /** Between the picture on the left and the sum on the right. */
    val gap: Int,
    val smallHeight: Int,
    val cardWidth: Int,
    /** The text of the card starts below the camera. */
    val cardPadding: Int,
    private val margin: Int
) {
    /** The small island, with sides just wide enough for [side]. */
    fun smallWidth(side: Int): Int = (gap + 2 * side).coerceAtMost(cardWidth)

    /** The most a side may take, so that the clock and the battery stay visible. */
    val widestSide: Int get() = ((cardWidth * 0.62f - gap) / 2).toInt().coerceAtLeast(margin * 4)

    companion object {
        fun of(
            screenWidth: Int,
            statusBar: Int,
            hole: CameraHole?,
            density: Float,
            inStatusBar: Boolean = true
        ): IslandShape {
            fun dp(value: Int) = (value * density).toInt()
            val camera = if (!inStatusBar) null else hole?.takeIf {
                it.width > 0 && it.height > 0 && it.width < screenWidth * 0.6f &&
                    abs(it.centerX - screenWidth / 2f) < screenWidth * 0.12f
            }
            val margin = dp(8)
            val centerX = camera?.centerX ?: (screenWidth / 2f)
            val reach = minOf(centerX, screenWidth - centerX).toInt()
            val lens = camera?.let { minOf(it.width, it.height) } ?: 0
            val height = (lens + dp(8)).coerceIn(dp(30), dp(44))
            val top = if (!inStatusBar) {
                dp(6)
            } else {
                val centerY = camera?.centerY ?: (statusBar.coerceAtLeast(dp(24)) / 2f)
                (centerY - height / 2f).toInt().coerceAtLeast(dp(1))
            }
            return IslandShape(
                centerX = centerX,
                top = top,
                gap = (camera?.width ?: 0) + dp(8),
                smallHeight = height,
                cardWidth = minOf(2 * reach - 2 * margin, dp(400)),
                cardPadding = if (camera == null) dp(16) else maxOf(camera.bottom - top + dp(8), dp(16)),
                margin = margin
            )
        }
    }
}

/**
 * Whether to use an existing Dynamic Island on the phone instead of drawing a new one.
 * When [isOpen] is false (no system or external island accepts the app), always returns false
 * so ARC Finance creates its own island. An unchecked island ([seen] == null) is used automatically
 * when it is trusted ([isGoogle] or [isTrustedNative]) or when the app cannot draw overlays yet.
 */
internal fun isPhoneIslandChosen(
    isOpen: Boolean,
    seen: Boolean?,
    isGoogle: Boolean,
    canDraw: Boolean,
    isTrustedNative: Boolean = isGoogle
) = isOpen && (seen ?: (isTrustedNative || !canDraw))

/** Recognises active third-party Dynamic Island services from enabled listener/accessibility lists. */
internal fun hasExternalDynamicService(enabledServices: String?, ownPackage: String): Boolean {
    if (enabledServices.isNullOrBlank()) return false
    val markers = listOf(
        "com.jamworks.dynamicspot",
        "com.d4viddf.hyperbridge",
        "dynamicspot",
        "dynamicisland",
        "dynamic.island",
        "dynamic_island",
        "dynamicbar",
        "fluidcapsule",
        "minicapsule",
        "magiccapsule",
        "materialcapsule"
    )
    return enabledServices.split(':', ';', ',')
        .map { it.substringBefore('/').trim().lowercase() }
        .filter { it.isNotEmpty() && it != ownPackage.lowercase() }
        .any { pkg -> markers.any { pkg.contains(it) } }
}
