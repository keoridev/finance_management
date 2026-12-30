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
    private val margin: Int,
    /** Not at the camera: the phone has its own island there. */
    val isUnder: Boolean = false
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
            inStatusBar: Boolean = true,
            /** Set by hand when the phone tells a wrong hole: its size, or 0, and how much lower it is. */
            size: Int = 0,
            shift: Int = 0,
            /** The lower edge of the phone's own island when it is up. */
            taken: Int = 0
        ): IslandShape {
            fun dp(value: Int) = (value * density).toInt()
            val found = if (!inStatusBar) null else hole?.takeIf {
                it.width > 0 && it.height > 0 && it.width < screenWidth * 0.6f &&
                    abs(it.centerX - screenWidth / 2f) < screenWidth * 0.12f
            }
            val camera = if (size == 0 && shift == 0 || !inStatusBar) found else {
                val lens = if (size > 0) size else found?.let { minOf(it.width, it.height) } ?: dp(26)
                val x = found?.centerX ?: (screenWidth / 2f)
                val y = (found?.centerY ?: (statusBar.coerceAtLeast(dp(24)) / 2f)) + shift
                val left = (x - lens / 2f).toInt()
                val top = (y - lens / 2f).toInt()
                CameraHole(left, top, left + lens, top + lens)
            }
            val margin = dp(8)
            if (taken > 0 && inStatusBar) {
                val middle = found?.centerX ?: (screenWidth / 2f)
                val side = minOf(middle, screenWidth - middle).toInt()
                return IslandShape(
                    centerX = middle,
                    top = taken + dp(6),
                    gap = dp(16),
                    smallHeight = dp(34),
                    cardWidth = minOf(2 * side - 2 * margin, dp(400)),
                    cardPadding = dp(16),
                    margin = margin,
                    isUnder = true
                )
            }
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
                cardPadding = if (camera == null) dp(16) else (camera.bottom - top + dp(8)).coerceIn(dp(16), height + dp(4)),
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
