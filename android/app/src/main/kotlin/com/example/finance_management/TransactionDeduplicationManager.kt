package com.example.finance_management

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log
import androidx.core.app.NotificationCompat
import org.json.JSONArray
import org.json.JSONObject
import java.util.Locale

/**
 * Transaction Deduplication & Sliding Window Manager implementing Section 3.3.
 * Resolves race conditions and merges UI screen captures with asynchronous push notifications.
 */
class TransactionDeduplicationManager private constructor(private val context: Context) {

    companion object {
        private const val TAG = "TxDedupManager"
        const val PREFS_KEY_PENDING_TXS = "arc_pending_bank_notifications"
        const val ACTION_TRANSACTION_EVENT = "com.example.finance_management.BANK_NOTIFICATION_RECEIVED"
        /** Payments waiting while the app is closed for long. */
        private const val MAX_QUEUE = 500
        private const val NOTIFICATION_CHANNEL_ID = "arc_finance_channel"

        @Volatile
        private var instance: TransactionDeduplicationManager? = null

        /** The channel of recorded payments, made when it is missing. */
        fun channel(context: Context): String {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val channel = NotificationChannel(
                    NOTIFICATION_CHANNEL_ID,
                    context.tr("ARC Finance Уведомления"),
                    NotificationManager.IMPORTANCE_HIGH
                ).apply {
                    description = context.tr("Автоматический шлюз банковских операций")
                    enableVibration(true)
                }
                (context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager)
                    .createNotificationChannel(channel)
            }
            return NOTIFICATION_CHANNEL_ID
        }

        fun getInstance(context: Context): TransactionDeduplicationManager {
            return instance ?: synchronized(this) {
                instance ?: TransactionDeduplicationManager(context.applicationContext).also {
                    instance = it
                }
            }
        }
    }

    private val dbHelper = TransactionDatabaseHelper(context)

    /** Records a payment read from a receipt, or returns null when it is known. */
    @Synchronized
    fun onUiTransactionCaptured(
        packageName: String,
        bank: String?,
        amount: Double,
        currency: String,
        merchant: String?,
        cardDigits: String?,
        balanceAfter: Double?,
        rawText: String,
        timestamp: Long,
        isIncome: Boolean
    ): StoredTransaction? {
        val tx = StoredTransaction(
            packageName = packageName, bank = bank, amount = amount, currency = currency, sourceType = "UI",
            status = "CONFIRMED_UI", merchant = merchant, cardDigits = cardDigits, balanceAfter = balanceAfter,
            rawText = rawText, createdAt = timestamp, isIncome = isIncome
        )
        if (TransactionMatcher.isKnownOnScreen(tx, recentLike(tx))) return null
        return record(tx)
    }

    /** Records a payment from a push or an SMS, or confirms the one read from the screen. */
    @Synchronized
    fun onPushNotificationCaptured(
        packageName: String,
        bank: String?,
        amount: Double,
        currency: String,
        merchant: String?,
        cardDigits: String?,
        balanceAfter: Double?,
        body: String,
        timestamp: Long,
        isIncome: Boolean
    ): StoredTransaction? {
        val tx = StoredTransaction(
            packageName = packageName, bank = bank, amount = amount, currency = currency, sourceType = "PUSH",
            status = "CONFIRMED_PUSH", merchant = merchant, cardDigits = cardDigits, balanceAfter = balanceAfter,
            rawText = body, createdAt = timestamp, isIncome = isIncome
        )
        val known = recentLike(tx)
        if (TransactionMatcher.isRepeatedPush(tx, known)) return null

        val fromScreen = TransactionMatcher.screenCaptureOf(known) ?: return record(tx)
        dbHelper.markVerifiedByPush(fromScreen.id, packageName, body)
        val verified = fromScreen.copy(
            status = "VERIFIED_BY_PUSH",
            isVerified = true,
            rawText = body,
            cardDigits = cardDigits ?: fromScreen.cardDigits,
            balanceAfter = balanceAfter ?: fromScreen.balanceAfter
        )
        saveToFlutterPendingQueue(verified)
        broadcastTransactionEvent(verified)
        return verified
    }

    private fun recentLike(tx: StoredTransaction): List<StoredTransaction> =
        dbHelper.findRecent(tx.amount, tx.createdAt - BankPatternConfig.DEFAULT_TTL_MS)
            .filter { TransactionMatcher.isSamePaymentPossible(tx, it) }

    private fun record(tx: StoredTransaction): StoredTransaction? {
        val id = dbHelper.insertTransaction(tx)
        if (id == -1L) return null
        val stored = tx.copy(id = id)
        saveToFlutterPendingQueue(stored)
        broadcastTransactionEvent(stored)
        postSystemNotification(stored)
        return stored
    }

    private fun postSystemNotification(tx: StoredTransaction) {
        try {
            val launchIntent = context.packageManager.getLaunchIntentForPackage(context.packageName)?.apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val pendingIntent = if (launchIntent != null) {
                PendingIntent.getActivity(
                    context,
                    (tx.id % 50000).toInt(),
                    launchIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
            } else null

            val number = if (context.areSumsHidden()) "***" else if (tx.amount == Math.floor(tx.amount)) "${tx.amount.toLong()}" else String.format(Locale.US, "%.2f", tx.amount)
            val currency = if (tx.currency == "KGS") "сом" else tx.currency
            val titleText = "${if (tx.isIncome) "+" else "−"}$number $currency"
            val bodyText = listOfNotNull(tx.merchant, tx.bank).joinToString(", ").ifEmpty { context.tr("Операция записана") }

            val builder = NotificationCompat.Builder(context, channel(context))
                .setSmallIcon(R.drawable.ic_stat_capybara)
                .setContentTitle(titleText)
                .setContentText(bodyText)
                .setStyle(NotificationCompat.BigTextStyle().bigText(bodyText))
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setAutoCancel(true)

            if (pendingIntent != null) {
                builder.setContentIntent(pendingIntent)
            }

            val id = (tx.id % 10000).toInt() + 8000
            builder.addAction(QuickNote.undo(context, id, listOf(tx.eventId)))
            Island.tell(
                context, id, builder,
                IslandNote(
                    sum = titleText,
                    title = tx.merchant ?: tx.bank ?: context.tr(if (tx.isIncome) "Доход" else "Расход"),
                    detail = listOfNotNull(
                        context.tr(if (tx.isIncome) "Доход записан" else "Расход записан"),
                        tx.bank.takeIf { tx.merchant != null }
                    ).joinToString(", "),
                    undoIds = listOf(tx.eventId)
                )
            )
        } catch (e: Exception) {
            Log.e(TAG, "Failed to post system notification: ${e.message}")
        }
    }

    private fun saveToFlutterPendingQueue(tx: StoredTransaction) = saveToQueue(tx.toJson())

    /** Hands an event over to Flutter, now or at its next start. */
    fun enqueue(event: JSONObject) {
        saveToQueue(event)
        broadcast(event)
    }

    private fun saveToQueue(event: JSONObject) {
        try {
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val queue = JSONArray(
                prefs.getString("flutter.$PREFS_KEY_PENDING_TXS", null)
                    ?: prefs.getString(PREFS_KEY_PENDING_TXS, null)
                    ?: "[]"
            )
            val eventId = event.optString("eventId")
            val at = (0 until queue.length()).firstOrNull { queue.getJSONObject(it).optString("eventId") == eventId }
            if (at != null) queue.put(at, event) else queue.put(event)
            while (queue.length() > MAX_QUEUE) queue.remove(0)

            prefs.edit()
                .putString("flutter.$PREFS_KEY_PENDING_TXS", queue.toString())
                .putString(PREFS_KEY_PENDING_TXS, queue.toString())
                .apply()
        } catch (e: Exception) {
            Log.e(TAG, "Error saving to Flutter queue: ${e.message}")
        }
    }

    private fun broadcastTransactionEvent(tx: StoredTransaction) = broadcast(tx.toJson())

    private fun broadcast(event: JSONObject) {
        context.sendBroadcast(Intent(ACTION_TRANSACTION_EVENT).apply {
            putExtra("event", event.toString())
            setPackage(context.packageName)
        })
    }
}
