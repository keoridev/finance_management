package com.example.finance_management

import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import org.json.JSONObject

/**
 * Payments seen lately. Only needed to recognise the same payment in a push and
 * on the screen: the history itself is kept by the Flutter side.
 */
class TransactionDatabaseHelper(context: Context) :
    SQLiteOpenHelper(context, "arc_transactions.db", null, 3) {

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            """
            CREATE TABLE transactions (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                bank TEXT,
                package_name TEXT NOT NULL,
                amount REAL NOT NULL,
                currency TEXT NOT NULL,
                is_income INTEGER NOT NULL,
                merchant TEXT,
                card_digits TEXT,
                balance_after REAL,
                source_type TEXT NOT NULL,
                status TEXT NOT NULL,
                is_verified INTEGER NOT NULL,
                raw_text TEXT NOT NULL,
                created_at INTEGER NOT NULL
            )
            """.trimIndent()
        )
        db.execSQL("CREATE INDEX idx_tx_created_at ON transactions (created_at)")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        db.execSQL("DROP TABLE IF EXISTS transactions")
        onCreate(db)
    }

    fun insertTransaction(tx: StoredTransaction): Long {
        // Older records are never compared with anything.
        writableDatabase.delete("transactions", "created_at < ?", arrayOf((tx.createdAt - KEEP_MS).toString()))
        return writableDatabase.insert("transactions", null, ContentValues().apply {
            put("bank", tx.bank)
            put("package_name", tx.packageName)
            put("amount", tx.amount)
            put("currency", tx.currency)
            put("is_income", if (tx.isIncome) 1 else 0)
            put("merchant", tx.merchant)
            put("card_digits", tx.cardDigits)
            put("balance_after", tx.balanceAfter)
            put("source_type", tx.sourceType)
            put("status", tx.status)
            put("is_verified", if (tx.isVerified) 1 else 0)
            put("raw_text", tx.rawText)
            put("created_at", tx.createdAt)
        })
    }

    fun markVerifiedByPush(id: Long, packageName: String, rawText: String) {
        writableDatabase.update("transactions", ContentValues().apply {
            put("is_verified", 1)
            put("status", "VERIFIED_BY_PUSH")
            put("package_name", packageName)
            put("raw_text", rawText)
        }, "id = ?", arrayOf(id.toString()))
    }

    /** Payments of the same sum since [since], newest first. */
    fun findRecent(amount: Double, since: Long): List<StoredTransaction> = readableDatabase.rawQuery(
        "SELECT * FROM transactions WHERE created_at >= ? AND ABS(amount - ?) < 0.01 ORDER BY created_at DESC, id DESC LIMIT 20",
        arrayOf(since.toString(), amount.toString())
    ).use { cursor -> generateSequence { if (cursor.moveToNext()) cursor.toTransaction() else null }.toList() }

    private fun Cursor.toTransaction(): StoredTransaction {
        fun text(name: String): String? = getString(getColumnIndexOrThrow(name))
        fun flag(name: String) = getInt(getColumnIndexOrThrow(name)) == 1
        val balance = getColumnIndexOrThrow("balance_after")
        return StoredTransaction(
            id = getLong(getColumnIndexOrThrow("id")),
            bank = text("bank"),
            packageName = text("package_name")!!,
            amount = getDouble(getColumnIndexOrThrow("amount")),
            currency = text("currency")!!,
            isIncome = flag("is_income"),
            merchant = text("merchant"),
            cardDigits = text("card_digits"),
            balanceAfter = if (isNull(balance)) null else getDouble(balance),
            sourceType = text("source_type")!!,
            status = text("status")!!,
            isVerified = flag("is_verified"),
            rawText = text("raw_text")!!,
            createdAt = getLong(getColumnIndexOrThrow("created_at"))
        )
    }

    private companion object {
        const val KEEP_MS = 24 * 60 * 60 * 1000L
    }
}

data class StoredTransaction(
    val id: Long = 0,
    /** A name from [BankPatternConfig.BANKS], or null when a wallet does not say it. */
    val bank: String?,
    val packageName: String,
    val amount: Double,
    val currency: String,
    val isIncome: Boolean,
    val merchant: String?,
    val cardDigits: String?,
    val balanceAfter: Double?,
    val sourceType: String,
    val status: String,
    val isVerified: Boolean = false,
    val rawText: String,
    val createdAt: Long
) {
    /** Lets Flutter recognise the same event in the broadcast and in the queue. */
    val eventId: String get() = "${createdAt}_$id"

    /** The event read by MBankParserService.fromEvent. */
    fun toJson(): JSONObject = JSONObject().apply {
        put("eventId", eventId)
        put("status", status)
        put("bank", bank)
        put("merchant", merchant)
        put("cardDigits", cardDigits)
        put("balanceAfter", balanceAfter)
        put("amount", amount)
        put("currency", currency)
        put("isIncome", isIncome)
        put("title", bank ?: "")
        put("body", rawText)
        put("timestamp", createdAt)
        put("source", if (sourceType == "UI") "screen" else "notification")
    }
}
