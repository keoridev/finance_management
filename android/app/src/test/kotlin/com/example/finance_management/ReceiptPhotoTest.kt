package com.example.finance_management

import com.google.zxing.BarcodeFormat
import com.google.zxing.qrcode.QRCodeWriter
import kotlin.math.cos
import kotlin.math.sin
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ReceiptPhotoTest {
    private val link = "https://tax.salyk.kg/tax-web-control/client/api/v1/ticket?date=20260917T175623" +
        "&sum=71950&fn_number=0000000000000002&regNumber=0000000000000003&tin=00000000000001" +
        "&type=3&operation_type=1&fd_number=172045&fm=4"

    private val width = 900
    private val height = 1300

    /** A turned code on a sheet, half of it in the shade. */
    private fun photo(turn: Double): IntArray {
        val code = QRCodeWriter().encode(link, BarcodeFormat.QR_CODE, 420, 420)
        return IntArray(width * height) { i ->
            val x = (i % width - 450).toDouble()
            val y = (i / width - 900).toDouble()
            val cx = (x * cos(turn) + y * sin(turn) + 210).toInt()
            val cy = (-x * sin(turn) + y * cos(turn) + 210).toInt()
            val isInk = cx in 0 until 420 && cy in 0 until 420 && code.get(cx, cy)
            grey(((if (isInk) 70 else 235) * (0.45 + 0.55 * (i % width) / width)).toInt())
        }
    }

    private fun grey(value: Int) = 0xFF shl 24 or (value shl 16) or (value shl 8) or value

    @Test
    fun findsTheCodeOnATurnedAndShadedSheet() {
        for (turn in listOf(0.0, 0.12, -0.3, 1.6)) {
            assertEquals("turned by $turn", link, ReceiptPhoto.decode(photo(turn), width, height))
        }
    }

    @Test
    fun aSheetWithoutACodeGivesNothing() {
        assertNull(ReceiptPhoto.decode(IntArray(300 * 300) { -1 }, 300, 300))
    }

    @Test
    fun lettersInTheShadeBecomeAsBlackAsInTheLight() {
        val side = 400
        // A thin line of ink every ten points, the light falls from the right.
        val pixels = IntArray(side * 60) { i ->
            grey(((if (i % side % 10 == 0) 90 else 230) * (0.35 + 0.65 * (i % side) / side)).toInt())
        }
        val even = EvenLight.apply(pixels, side, 60)
        for (x in listOf(20, 200, 380)) {
            assertTrue("ink at $x", even[30 * side + x] and 0xFF < 60)
            assertTrue("paper at $x", even[30 * side + x + 5] and 0xFF > 200)
        }
    }
}
