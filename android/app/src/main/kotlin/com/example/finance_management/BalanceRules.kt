package com.example.finance_management

import android.content.Context
import org.json.JSONObject

/**
 * Where the balance stands on the main screen of a bank, as shown by the
 * person: the texts right above and below it. Digits are zeros in both.
 */
data class BalanceRule(val above: String, val below: String) {

    /** The sum at the place of the rule, or null when it is not on this screen. */
    fun find(texts: List<String>): Double? {
        val hidden = texts.map(ScreenReadLog::hideDigits)
        val places = texts.indices.filter { i ->
            texts[i].any(Char::isDigit) &&
                hidden.getOrElse(i - 1) { "" } == above && hidden.getOrElse(i + 1) { "" } == below
        }
        // Two such places mean that the rule says too little.
        return places.singleOrNull()?.let { BankScreenParser.sumAt(texts, it) }
    }
}

object BalanceRules {
    private const val PREFS = "arc_balance_rules"

    fun of(context: Context, bank: String): BalanceRule? = try {
        prefs(context).getString(bank, null)?.let {
            val json = JSONObject(it)
            BalanceRule(json.getString("above"), json.getString("below"))
        }
    } catch (_: Exception) {
        null
    }

    fun save(context: Context, bank: String, rule: BalanceRule) {
        val json = JSONObject().put("above", rule.above).put("below", rule.below)
        prefs(context).edit().putString(bank, json.toString()).apply()
    }

    fun forget(context: Context, bank: String) = prefs(context).edit().remove(bank).apply()

    /** The banks that have a rule. */
    fun banks(context: Context): List<String> = prefs(context).all.keys.toList()

    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
}
