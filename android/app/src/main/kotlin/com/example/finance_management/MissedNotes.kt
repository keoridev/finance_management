package com.example.finance_management

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/**
 * Notifications of banks that name a sum but do not say whether it came or
 * went. They wait for the person on the screen of the banks and never leave the
 * phone. Codes and refusals are not kept.
 */
object MissedNotes {
    private const val KEY = "arc_missed_notes"
    private const val MAX = 10
    private const val KEEP_MS = 14 * 24 * 60 * 60 * 1000L

    @Synchronized
    fun add(context: Context, note: BankNote, at: Long) {
        val sum = note.sum ?: return
        val known = entries(context)
        // A bank may post the same message again.
        if (known.any { it.optString("body") == note.message && at - it.optLong("timestamp") < 60_000 }) return
        save(context, listOf(JSONObject().apply {
            put("eventId", "missed_$at")
            put("status", "CONFIRMED_PUSH")
            put("source", "notification")
            put("bank", note.bank)
            put("title", note.bank.orEmpty())
            put("body", note.message)
            put("amount", sum.amount)
            put("currency", sum.currency)
            put("cardDigits", note.digits)
            put("balanceAfter", note.balance)
            put("timestamp", at)
        }) + known)
    }

    /** Newest first, as a JSON array. */
    fun read(context: Context): String = JSONArray(entries(context)).toString()

    @Synchronized
    fun remove(context: Context, eventId: String) = save(context, entries(context).filter { it.optString("eventId") != eventId })

    private fun entries(context: Context): List<JSONObject> = runCatching {
        val all = JSONArray(prefs(context).getString(KEY, null) ?: "[]")
        val since = System.currentTimeMillis() - KEEP_MS
        (0 until all.length()).map(all::getJSONObject).filter { it.optLong("timestamp") > since }
    }.getOrDefault(emptyList())

    private fun save(context: Context, notes: List<JSONObject>) =
        prefs(context).edit().putString(KEY, JSONArray(notes.take(MAX)).toString()).apply()

    private fun prefs(context: Context) = context.getSharedPreferences("arc_diagnostics", Context.MODE_PRIVATE)
}
