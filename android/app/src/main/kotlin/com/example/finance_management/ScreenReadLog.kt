package com.example.finance_management

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/**
 * The last bank screens the service saw and what it took from them, so that the
 * person can see why a balance was not read. Digits are never kept: every one
 * becomes a zero. The log stays on the phone.
 */
object ScreenReadLog {
    private const val KEY = "arc_bank_screen_log"
    /** Kept for every bank, so that one bank does not push out another. */
    private const val MAX_SCREENS = 3
    private const val MAX_TEXTS = 80
    private const val MAX_LENGTH = 80
    private val DIGIT = Regex("\\d")
    private var lastWritten: String? = null

    fun hideDigits(text: String): String = DIGIT.replace(text.take(MAX_LENGTH), "0")

    fun add(context: Context, bank: String, pkg: String, texts: List<String>, result: String) {
        val hidden = texts.take(MAX_TEXTS).map(::hideDigits)
        // The same screen is read many times.
        val signature = "$pkg|$result|${hidden.hashCode()}"
        if (signature == lastWritten) return
        lastWritten = signature

        val entry = JSONObject().apply {
            put("bank", bank)
            put("package", pkg)
            put("result", result)
            put("texts", JSONArray(hidden))
            put("timestamp", System.currentTimeMillis())
        }
        val old = try {
            JSONArray(read(context))
        } catch (_: Exception) {
            JSONArray()
        }
        val all = JSONArray().put(entry)
        var ofThisBank = 1
        for (i in 0 until old.length()) {
            val screen = old.getJSONObject(i)
            if (screen.optString("bank") == bank && ++ofThisBank > MAX_SCREENS) continue
            all.put(screen)
        }
        prefs(context).edit().putString(KEY, all.toString()).apply()
    }

    /** Newest first, as a JSON array. */
    fun read(context: Context): String = prefs(context).getString(KEY, null) ?: "[]"

    private fun prefs(context: Context) = context.getSharedPreferences("arc_diagnostics", Context.MODE_PRIVATE)
}
