package com.example.finance_management

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class WordsTest {

    private fun slots(text: String) = Regex("\\{\\d}").findAll(text).map { it.value }.sorted().toList()

    @Test
    fun translationsKeepTheirSlots() {
        assertEquals(emptyList<String>(), KYRGYZ.filter { (ru, ky) -> slots(ru) != slots(ky) }.keys.toList())
    }

    @Test
    fun everyPhraseIsTranslated() {
        val call = Regex("\\btr\\(\\s*\"((?:[^\"\\\\$]|\\\\.)*)\"")
        val sources = File("src/main/kotlin").walk().filter { it.extension == "kt" }.toList()
        val used = sources.flatMap { file -> call.findAll(file.readText()).map { it.groupValues[1] }.toList() }
        assertTrue("found ${used.size}", used.size > 40)
        assertEquals(emptyList<String>(), used.filter { it !in KYRGYZ })
    }
}
