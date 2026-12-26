package com.example.finance_management

import android.content.Context
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import com.tom_roush.pdfbox.io.MemoryUsageSetting
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.pdmodel.encryption.InvalidPasswordException
import com.tom_roush.pdfbox.text.PDFTextStripper
import com.tom_roush.pdfbox.text.TextPosition
import java.io.File
import java.io.StringWriter

/** A word and its place: left, top, width and height in points of the page. */
class PlacedWord(val page: Int, val x: Float, val y: Float, val width: Float, val height: Float, val text: String)

/** The file is closed with a password. */
class LockedPdfException : Exception("locked")

/**
 * The words of a PDF with their places, as the PDF itself has them. No
 * recognition, so the digits are exact. A scan has none.
 */
object PdfWords {

    /** A year of operations fits in. */
    private const val MAX_PAGES = 200

    fun read(context: Context, file: File): List<PlacedWord> {
        PDFBoxResourceLoader.init(context)
        val document = try {
            PDDocument.load(file, MemoryUsageSetting.setupTempFileOnly().setTempDir(context.cacheDir))
        } catch (_: InvalidPasswordException) {
            throw LockedPdfException()
        }
        document.use {
            val collector = Collector()
            collector.endPage = MAX_PAGES
            collector.writeText(it, StringWriter())
            return collector.words
        }
    }

    /** Lines of text for the rules that read receipts. */
    fun textOf(words: List<PlacedWord>): String {
        val lines = mutableListOf<MutableList<PlacedWord>>()
        for (word in words.sortedWith(compareBy({ it.page }, { it.y + it.height / 2 }))) {
            val first = lines.lastOrNull()?.first()
            val isSameLine = first != null && first.page == word.page &&
                Math.abs(first.y + first.height / 2 - word.y - word.height / 2) < minOf(first.height, word.height) / 2
            if (isSameLine) lines.last().add(word) else lines.add(mutableListOf(word))
        }
        return lines.joinToString("\n") { line -> line.sortedBy { it.x }.joinToString(" ") { it.text } }
    }

    /** What the Flutter side takes: the texts and five numbers for each. */
    fun describe(words: List<PlacedWord>): Map<String, Any> = mapOf(
        "texts" to words.map { it.text },
        "boxes" to words.flatMap { listOf(it.page.toDouble(), it.x.toDouble(), it.y.toDouble(), it.width.toDouble(), it.height.toDouble()) }.toDoubleArray()
    )

    private class Collector : PDFTextStripper() {
        val words = mutableListOf<PlacedWord>()

        override fun writeString(text: String, positions: MutableList<TextPosition>) {
            var letters = mutableListOf<TextPosition>()
            fun flush() {
                if (letters.isEmpty()) return
                val word = letters.joinToString("") { it.unicode.orEmpty() }
                    .replace("\u0000", "").replace("\u00AD", "")
                if (word.isNotBlank()) {
                    val left = letters.minOf { it.xDirAdj }
                    val right = letters.maxOf { it.xDirAdj + it.widthDirAdj }
                    // The height of the letters themselves differs from word to word.
                    val height = letters.maxOf { it.fontSizeInPt }.takeIf { it > 1 } ?: letters.maxOf { it.heightDir }
                    words.add(PlacedWord(currentPageNo, left, letters.first().yDirAdj - height, right - left, height, word))
                }
                letters = mutableListOf()
            }
            for (position in positions) {
                if (position.unicode.isNullOrBlank()) flush() else letters.add(position)
            }
            flush()
        }
    }
}
