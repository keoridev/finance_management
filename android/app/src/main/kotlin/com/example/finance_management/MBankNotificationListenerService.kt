package com.example.finance_management

import android.app.Notification
import android.content.Context
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log

class MBankNotificationListenerService : NotificationListenerService() {

    companion object {
        private const val TAG = "MBankListener"

        @Volatile
        var isListenerRunning = false

        @Volatile
        internal var instance: MBankNotificationListenerService? = null
            private set
    }

    override fun onListenerConnected() {
        super.onListenerConnected()
        isListenerRunning = true
        instance = this
        Log.i(TAG, "MBankNotificationListener connected")
        try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            prefs.edit()
                .putBoolean("flutter.arc_listener_confirmed_enabled", true)
                .putBoolean("arc_listener_confirmed_enabled", true)
                .apply()
        } catch (_: Exception) {}
    }

    override fun onListenerDisconnected() {
        isListenerRunning = false
        instance = null
        super.onListenerDisconnected()
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        super.onNotificationPosted(sbn)
        if (sbn == null) return

        try {
            val pkg = sbn.packageName?.lowercase() ?: ""
            // CRITICAL: NEVER capture notifications from our own app!
            if (pkg.isEmpty() || pkg == packageName.lowercase() || pkg.contains("finance_management")) {
                return
            }

            val notification = sbn.notification ?: return
            val extras = notification.extras ?: return

            val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim() ?: ""
            val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.trim() ?: ""
            val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()?.trim() ?: ""
            if (title.isEmpty() && text.isEmpty() && bigText.isEmpty()) return

            val note = BankNote.read(pkg, title, text, bigText) ?: return
            when (note.verdict) {
                BankNote.Verdict.NOTHING -> return
                BankNote.Verdict.UNCLEAR -> return MissedNotes.add(this, note, sbn.postTime)
                BankNote.Verdict.BALANCE -> return publishBalance(note, sbn.postTime)
                BankNote.Verdict.PAYMENT -> Unit
            }
            val sum = note.sum ?: return
            val recorded = TransactionDeduplicationManager.getInstance(this).onPushNotificationCaptured(
                packageName = pkg,
                bank = note.bank,
                amount = sum.amount,
                currency = sum.currency,
                merchant = note.merchant,
                cardDigits = note.digits,
                balanceAfter = note.balance,
                body = note.message,
                timestamp = sbn.postTime,
                isIncome = note.isIncome
            )
            // The payment is known from another app, but the balance may be new.
            if (recorded == null) publishBalance(note, sbn.postTime)
        } catch (e: Exception) {
            Log.e(TAG, "Error handling notification: ${e.message}", e)
        }
    }

    private fun publishBalance(note: BankNote, at: Long) {
        BankBalanceStore.publish(this, note.bank ?: return, ScreenAccount(note.digits, note.balance ?: return), at)
    }
}
