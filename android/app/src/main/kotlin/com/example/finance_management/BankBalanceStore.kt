package com.example.finance_management

import android.content.Context
import android.content.Intent
import org.json.JSONObject

/** Hands the balances of the accounts over to Flutter. */
object BankBalanceStore {
    const val ACTION = "com.example.finance_management.BANK_BALANCE_SCRAPED"
    private const val KEY = "arc_scraped_bank_balances"

    /** Every card has its own entry, so banks do not overwrite each other. */
    fun publish(context: Context, bank: String, account: ScreenAccount, timestamp: Long) {
        val entry = JSONObject().apply {
            put("bank", bank)
            put("digits", account.digits)
            put("balance", account.balance)
            put("timestamp", timestamp)
        }
        val prefs = prefs(context)
        val all = try {
            JSONObject(prefs.getString(KEY, null) ?: "{}")
        } catch (_: Exception) {
            JSONObject()
        }
        all.put("$bank|${account.digits ?: ""}", entry)
        prefs.edit().putString(KEY, all.toString()).apply()

        context.sendBroadcast(Intent(ACTION).apply {
            putExtra("event", entry.toString())
            setPackage(context.packageName)
        })
    }

    /** All balances read since the last [clear], as a JSON object. */
    fun pending(context: Context): String = prefs(context).getString(KEY, null) ?: "{}"

    fun clear(context: Context) = prefs(context).edit().remove(KEY).apply()

    private fun prefs(context: Context) =
        context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
}
