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

            val isWallet = BankPatternConfig.isWallet(pkg)
            // Any app may name a bank in its title, so only SMS are trusted by sender.
            val bank = BankPatternConfig.bankByPackage(pkg)
                ?: if (BankPatternConfig.isSmsApp(pkg)) BankPatternConfig.bankBySender(title) else null
            if (bank == null && !isWallet) return

            val body = if (bigText.contains(text)) bigText else listOf(text, bigText).filter { it.isNotEmpty() }.joinToString(". ")
            // The title may hold the sum («−500 с») or the shop, not only the name of the bank.
            val isNamed = title.isEmpty() || title in body || BankPatternConfig.bankBySender(title) != null
            val message = if (isNamed) body else "$title. $body"
            val balance = BankPatternConfig.balanceIn(message)
            val digits = BankScreenParser.maskOf(message)

            if (!isWallet && BankPatternConfig.isNotAPayment(message)) {
                if (balance != null && BankPatternConfig.isBalanceMessage(message)) {
                    BankBalanceStore.publish(this, bank!!.name, ScreenAccount(digits, balance), sbn.postTime)
                }
                return
            }
            val sum = BankPatternConfig.extractTransactionAmount(message) ?: return

            val recorded = TransactionDeduplicationManager.getInstance(this).onPushNotificationCaptured(
                packageName = pkg,
                bank = bank?.name,
                amount = sum.amount,
                currency = sum.currency,
                // Google Wallet puts the shop into the title.
                merchant = if (isWallet) title.ifEmpty { null } else null,
                cardDigits = digits,
                balanceAfter = balance,
                body = message,
                timestamp = sbn.postTime,
                isIncome = !isWallet && BankPatternConfig.isIncome(message, sum)
            )
            // The payment is known from another app, but the balance may be new.
            if (recorded == null && balance != null && bank != null) {
                BankBalanceStore.publish(this, bank.name, ScreenAccount(digits, balance), sbn.postTime)
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error handling notification: ${e.message}", e)
        }
    }
}
