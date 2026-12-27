package com.example.finance_management

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ColorMatrix
import android.graphics.ColorMatrixColorFilter
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import com.googlecode.tesseract.android.TessBaseAPI
import java.io.File

/**
 * Reads the text of a picture or a PDF on the phone itself (Tesseract, the
 * models are inside the app). Nothing leaves the device.
 */
object TextReader {

    private const val LANGUAGES = "rus+eng"
    private const val MAX_SIDE = 2400

    /** Recognition takes seconds for every page. */
    private const val MAX_SCANNED_PAGES = 12

    /** From pixels of the drawn page to something like points. */
    private const val SCAN_SCALE = 0.35f

    fun read(context: Context, file: File): String {
        val pictures = if (isPdf(file)) pagesOf(file) else sequenceOf(decode(file))
        return recognise(context, pictures) { utF8Text.orEmpty() }.joinToString("\n")
    }

    /** A photo made ready by [ReceiptPhoto]. Wide gaps between columns stay. */
    fun readPrepared(context: Context, picture: Bitmap): String {
        val tesseract = TessBaseAPI()
        try {
            check(tesseract.init(prepareModels(context), LANGUAGES)) { "no language data" }
            tesseract.pageSegMode = TessBaseAPI.PageSegMode.PSM_SINGLE_BLOCK
            tesseract.setVariable("preserve_interword_spaces", "1")
            tesseract.setImage(picture)
            return tesseract.utF8Text.orEmpty()
        } finally {
            tesseract.recycle()
            picture.recycle()
        }
    }

    /** The words of a scanned statement with their places on the page. */
    fun words(context: Context, file: File): List<PlacedWord> =
        recognise(context, pagesOf(file, MAX_SCANNED_PAGES)) { wordsOf() }
            .flatMapIndexed { page, words ->
                words.map { (text, box) ->
                    PlacedWord(
                        page + 1, box.left * SCAN_SCALE, box.top * SCAN_SCALE,
                        box.width() * SCAN_SCALE, box.height() * SCAN_SCALE, text
                    )
                }
            }

    private fun TessBaseAPI.wordsOf(): List<Pair<String, Rect>> {
        // The iterator exists only after recognition.
        utF8Text
        val iterator = resultIterator ?: return emptyList()
        val level = TessBaseAPI.PageIteratorLevel.RIL_WORD
        val words = mutableListOf<Pair<String, Rect>>()
        try {
            iterator.begin()
            do {
                val text = iterator.getUTF8Text(level)?.trim().orEmpty()
                // The height of the whole line: letters are of different height.
                val line = iterator.getBoundingRect(TessBaseAPI.PageIteratorLevel.RIL_TEXTLINE)
                val word = iterator.getBoundingRect(level)
                if (text.isNotEmpty()) words.add(text to Rect(word.left, line.top, word.right, line.bottom))
            } while (iterator.next(level))
        } finally {
            iterator.delete()
        }
        return words
    }

    private fun <T> recognise(context: Context, pictures: Sequence<Bitmap>, read: TessBaseAPI.() -> T): List<T> {
        val tesseract = TessBaseAPI()
        try {
            check(tesseract.init(prepareModels(context), LANGUAGES)) { "no language data" }
            // One block: a label and its value stay in one line.
            tesseract.pageSegMode = TessBaseAPI.PageSegMode.PSM_SINGLE_BLOCK
            return pictures.map { picture ->
                val prepared = prepare(picture)
                tesseract.setImage(prepared)
                val result = tesseract.read()
                prepared.recycle()
                picture.recycle()
                result
            }.toList()
        } finally {
            tesseract.recycle()
        }
    }

    fun isPdf(file: File): Boolean = file.inputStream().use {
        val head = ByteArray(4)
        it.read(head) == 4 && String(head) == "%PDF"
    }

    /** Tesseract reads from files, so the models are copied out of the APK once. */
    private fun prepareModels(context: Context): String {
        val folder = File(context.filesDir, "tessdata").apply { mkdirs() }
        val version = context.packageManager.getPackageInfo(context.packageName, 0).lastUpdateTime
        val stamp = File(folder, "stamp")
        if (!stamp.exists() || stamp.readText() != "$version") {
            for (language in LANGUAGES.split('+')) {
                val name = "$language.traineddata"
                context.assets.open("tessdata/$name").use { input ->
                    File(folder, name).outputStream().use { input.copyTo(it) }
                }
            }
            stamp.writeText("$version")
        }
        return context.filesDir.absolutePath
    }

    private fun decode(file: File): Bitmap {
        val size = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.path, size)
        var sample = 1
        while (maxOf(size.outWidth, size.outHeight) / sample > MAX_SIDE * 2) sample *= 2
        return BitmapFactory.decodeFile(file.path, BitmapFactory.Options().apply { inSampleSize = sample })
            ?: error("not a picture")
    }

    /** One page in the memory at a time. A receipt is a page or two. */
    private fun pagesOf(file: File, limit: Int = 2): Sequence<Bitmap> = sequence {
        ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY).use { descriptor ->
            PdfRenderer(descriptor).use { pdf ->
                for (index in 0 until minOf(pdf.pageCount, limit)) {
                    val bitmap = pdf.openPage(index).use { page ->
                        val scale = 1600f / page.width
                        val height = minOf((page.height * scale).toInt(), MAX_SIDE * 2)
                        val bitmap = Bitmap.createBitmap(1600, height, Bitmap.Config.ARGB_8888)
                        bitmap.eraseColor(Color.WHITE)
                        page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                        bitmap
                    }
                    yield(bitmap)
                }
            }
        }
    }

    /**
     * Grey, dark letters on light (bank apps have dark themes) and big enough:
     * what recognition reads best.
     */
    private fun prepare(source: Bitmap): Bitmap {
        val longest = maxOf(source.width, source.height)
        val scale = when {
            longest > MAX_SIDE -> MAX_SIDE.toFloat() / longest
            source.width < 1000 -> minOf(1000f / source.width, MAX_SIDE.toFloat() / longest)
            else -> 1f
        }
        val width = (source.width * scale).toInt().coerceAtLeast(1)
        val height = (source.height * scale).toInt().coerceAtLeast(1)

        val small = Bitmap.createScaledBitmap(source, 16, 16, true)
        var light = 0
        for (x in 0 until 16) for (y in 0 until 16) {
            val pixel = small.getPixel(x, y)
            light += (Color.red(pixel) * 3 + Color.green(pixel) * 6 + Color.blue(pixel)) / 10
        }
        val isDark = light / 256 < 110

        val grey = ColorMatrix().apply { setSaturation(0f) }
        if (isDark) {
            grey.postConcat(ColorMatrix(floatArrayOf(
                -1f, 0f, 0f, 0f, 255f,
                0f, -1f, 0f, 0f, 255f,
                0f, 0f, -1f, 0f, 255f,
                0f, 0f, 0f, 1f, 0f
            )))
        }
        val result = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        Canvas(result).apply {
            drawColor(Color.WHITE)
            val paint = Paint(Paint.FILTER_BITMAP_FLAG).apply { colorFilter = ColorMatrixColorFilter(grey) }
            drawBitmap(source, null, Rect(0, 0, width, height), paint)
        }
        return result
    }
}
