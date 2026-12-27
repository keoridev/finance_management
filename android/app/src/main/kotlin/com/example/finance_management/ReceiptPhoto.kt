package com.example.finance_management

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import com.google.zxing.BarcodeFormat
import com.google.zxing.BinaryBitmap
import com.google.zxing.DecodeHintType
import com.google.zxing.RGBLuminanceSource
import com.google.zxing.common.GlobalHistogramBinarizer
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.qrcode.QRCodeReader
import java.io.File

/** A photo of a paper receipt, read on the phone itself. */
object ReceiptPhoto {

    /** Receipts are long and their letters are small. */
    private const val MAX_SIDE = 3000

    /** What the QR code says, or null when there is none in sight. */
    fun qr(file: File): String? {
        for (side in intArrayOf(1400, 2400)) {
            val picture = open(file, side)
            val pixels = pixelsOf(picture)
            val (width, height) = picture.width to picture.height
            picture.recycle()
            decode(pixels, width, height)?.let { return it }
        }
        return null
    }

    internal fun decode(pixels: IntArray, width: Int, height: Int): String? {
        val source = RGBLuminanceSource(width, height, pixels)
        val hints = mapOf(
            DecodeHintType.TRY_HARDER to true,
            DecodeHintType.POSSIBLE_FORMATS to listOf(BarcodeFormat.QR_CODE)
        )
        return listOf(HybridBinarizer(source), GlobalHistogramBinarizer(source)).firstNotNullOfOrNull {
            runCatching { QRCodeReader().decode(BinaryBitmap(it), hints).text }.getOrNull()
        }
    }

    fun text(context: Context, file: File): String {
        val picture = open(file, MAX_SIDE)
        val (width, height) = picture.width to picture.height
        val even = EvenLight.apply(pixelsOf(picture), width, height)
        picture.recycle()
        return TextReader.readPrepared(context, Bitmap.createBitmap(even, width, height, Bitmap.Config.ARGB_8888))
    }

    private fun pixelsOf(picture: Bitmap) = IntArray(picture.width * picture.height).also {
        picture.getPixels(it, 0, picture.width, 0, 0, picture.width, picture.height)
    }

    /** The picture as the person sees it: cameras turn it with a mark in the file. */
    private fun open(file: File, side: Int): Bitmap {
        val size = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.path, size)
        val longest = maxOf(size.outWidth, size.outHeight)
        var sample = 1
        while (longest / (sample * 2) >= side) sample *= 2
        val raw = BitmapFactory.decodeFile(file.path, BitmapFactory.Options().apply { inSampleSize = sample })
            ?: error("not a picture")
        val turn = when (runCatching { ExifInterface(file.path) }.getOrNull()
            ?.getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)) {
            ExifInterface.ORIENTATION_ROTATE_90 -> 90f
            ExifInterface.ORIENTATION_ROTATE_180 -> 180f
            ExifInterface.ORIENTATION_ROTATE_270 -> 270f
            else -> 0f
        }
        val scale = minOf(1f, side.toFloat() / maxOf(raw.width, raw.height))
        if (turn == 0f && scale == 1f) return raw
        val matrix = Matrix().apply {
            postScale(scale, scale)
            postRotate(turn)
        }
        val turned = Bitmap.createBitmap(raw, 0, 0, raw.width, raw.height, matrix, true)
        if (turned !== raw) raw.recycle()
        return turned
    }
}

/**
 * Takes shadows away: every point is compared with the paper around it, so pale
 * letters in the dark corner become as black as the ones in the light.
 * Knows nothing about Android.
 */
object EvenLight {
    /** Darker than this part of the paper is ink, lighter than that is paper. */
    private const val INK = 0.55f
    private const val PAPER = 0.95f

    fun apply(pixels: IntArray, width: Int, height: Int): IntArray {
        val radius = maxOf(8, width / 40)
        // Sums of all the points above and to the left; a row at a time is enough.
        val sums = LongArray((width + 1) * (height + 1))
        for (y in 0 until height) {
            var row = 0L
            for (x in 0 until width) {
                row += grey(pixels[y * width + x])
                sums[(y + 1) * (width + 1) + x + 1] = sums[y * (width + 1) + x + 1] + row
            }
        }
        return IntArray(pixels.size) { i ->
            val x = i % width
            val y = i / width
            val left = maxOf(0, x - radius)
            val top = maxOf(0, y - radius)
            val right = minOf(width, x + radius + 1)
            val bottom = minOf(height, y + radius + 1)
            val around = sums[bottom * (width + 1) + right] - sums[top * (width + 1) + right] -
                sums[bottom * (width + 1) + left] + sums[top * (width + 1) + left]
            val average = around.toFloat() / ((right - left) * (bottom - top))
            val part = (grey(pixels[i]) / (average + 1) - INK) / (PAPER - INK)
            val value = (part * 255).toInt().coerceIn(0, 255)
            0xFF shl 24 or (value shl 16) or (value shl 8) or value
        }
    }

    private fun grey(pixel: Int): Int =
        ((pixel shr 16 and 0xFF) * 3 + (pixel shr 8 and 0xFF) * 6 + (pixel and 0xFF)) / 10
}
