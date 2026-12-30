package com.example.finance_management

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class IslandShapeTest {

    private fun shape(width: Int = 1080, hole: CameraHole? = null) = IslandShape.of(width, 100, hole, 3f)

    @Test
    fun standsAroundTheCamera() {
        // The phone tells the box from the edge of the screen down to the end of the lens.
        val hole = CameraHole(504, 0, 576, 108)
        val shape = shape(hole = hole)
        assertEquals(540f, shape.centerX)
        assertEquals(72f, hole.centerY)
        assertTrue(shape.top <= 36 && shape.top + shape.smallHeight >= 108)
        assertTrue("the words are below the camera", shape.top + shape.cardPadding >= 108)
        assertTrue("the sides do not go under the camera", shape.gap >= hole.width)
    }

    /** Some phones tell a box much bigger than the lens. */
    @Test
    fun aHoleSetByHandIsUsedInsteadOfTheTold() {
        val told = CameraHole(400, 0, 680, 160)
        val wrong = shape(hole = told)
        val right = IslandShape.of(1080, 100, told, 3f, size = 80, shift = -12)
        assertEquals(540f, right.centerX)
        assertEquals(80 + 24, right.gap)
        assertTrue(right.gap < wrong.gap && right.cardPadding < wrong.cardPadding)
        // Also where the phone tells nothing.
        val none = IslandShape.of(1080, 100, null, 3f, size = 80)
        assertEquals(104, none.gap)
        assertTrue(none.cardPadding <= none.smallHeight + 12)
    }

    @Test
    fun theIslandOfThePhoneIsNotCovered() {
        val hole = CameraHole(500, 0, 580, 100)
        val under = IslandShape.of(1080, 100, hole, 3f, taken = 120)
        assertTrue(under.isUnder && under.top > 120)
        // No empty band for the camera, and the same width, so that it can move while shown.
        assertEquals(48, under.cardPadding)
        assertEquals(shape(hole = hole).cardWidth, under.cardWidth)
        assertEquals(shape(hole = hole).centerX, under.centerX)
        // Windows below the status bar are away from it anyway.
        assertTrue(!IslandShape.of(1080, 100, hole, 3f, inStatusBar = false, taken = 120).isUnder)
    }

    @Test
    fun phonesWithAnIslandOfTheirOwn() {
        assertTrue(PhoneIsland.hasOne("vivo", "vivo") && PhoneIsland.hasOne("Xiaomi", "POCO"))
        assertTrue(!PhoneIsland.hasOne("Google", "google") && !PhoneIsland.hasOne(null, null))
    }

    @Test
    fun aCameraInTheCornerIsLeftAlone() {
        val shape = shape(hole = CameraHole(40, 0, 120, 110))
        assertEquals(540f, shape.centerX)
        assertEquals(24, shape.gap)
    }

    @Test
    fun aPhoneWithoutACameraInTheScreenHasItToo() {
        val shape = shape()
        assertEquals(540f, shape.centerX)
        assertTrue(shape.top >= 0)
    }

    @Test
    fun aCameraNextToTheMiddleKeepsTheCardOnTheScreen() {
        val shape = shape(hole = CameraHole(420, 10, 500, 90))
        assertTrue(shape.centerX - shape.cardWidth / 2f >= 0)
        assertTrue(shape.centerX + shape.cardWidth / 2f <= 1080)
    }

    @Test
    fun aLongSumDoesNotCoverTheClock() {
        val shape = shape(hole = CameraHole(504, 0, 576, 108))
        assertTrue(shape.smallWidth(shape.widestSide) <= 1080 * 0.65)
        assertEquals(shape.cardWidth, shape.smallWidth(5000))
    }

    /** Android says "allowed" on phones whose maker shows nothing. */
    @Test
    fun anUncheckedIslandOfThePhoneDoesNotReplaceTheOwnOne() {
        fun chosen(
            isOpen: Boolean = true,
            seen: Boolean? = null,
            isGoogle: Boolean = false,
            canDraw: Boolean = true,
            isTrustedNative: Boolean = isGoogle
        ) = isPhoneIslandChosen(isOpen, seen, isGoogle, canDraw, isTrustedNative)
        assertEquals(false, chosen())
        assertEquals(true, chosen(seen = true))
        assertEquals(true, chosen(isGoogle = true))
        assertEquals(true, chosen(isTrustedNative = true))
        assertEquals(false, chosen(isGoogle = true, seen = false))
        assertEquals(false, chosen(isTrustedNative = true, seen = false))
        // Without the permission to draw there is nothing to lose.
        assertEquals(true, chosen(canDraw = false))
        assertEquals(false, chosen(canDraw = false, seen = false))
        assertEquals(false, chosen(isOpen = false, seen = true))
        assertEquals(false, chosen(isOpen = false, isTrustedNative = true))
    }

    @Test
    fun detectsActiveExternalDynamicIslandServicesWithoutMatchingSelf() {
        val own = "com.example.finance_management"
        assertEquals(
            false,
            hasExternalDynamicService("$own/.MBankNotificationListenerService", own)
        )
        assertEquals(
            true,
            hasExternalDynamicService(
                "$own/.MBankNotificationListenerService:com.jamworks.dynamicspot/.NotificationService",
                own
            )
        )
        assertEquals(
            true,
            hasExternalDynamicService("com.d4viddf.hyperbridge/.BridgeService", own)
        )
    }

    @Test
    fun applicationOverlayBelowStatusBarDoesNotReserveDeadCameraHolePadding() {
        val hole = CameraHole(504, 0, 576, 108)
        val shape = IslandShape.of(1080, 100, hole, 3f, inStatusBar = false)
        assertEquals(18, shape.top)
        assertEquals(48, shape.cardPadding)
    }
}
