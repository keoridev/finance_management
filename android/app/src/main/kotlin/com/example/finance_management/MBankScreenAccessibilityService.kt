package com.example.finance_management

import android.accessibilityservice.AccessibilityService
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import androidx.core.app.NotificationCompat
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.text.InputType
import android.util.Log
import android.util.TypedValue
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.Button
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.HorizontalScrollView
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import org.json.JSONObject
import java.util.Locale
import java.util.regex.Pattern

/**
 * Reads the screens of the banks: receipts become transactions, the main screen
 * gives the balances. Also shows the windows over other apps: the pause before a
 * payment, the quick entry and the social media block. What is on the screen is
 * decided by [BankScreenParser].
 */
class MBankScreenAccessibilityService : AccessibilityService() {

    companion object {
        private const val TAG = "MBankAccessibility"
        private const val FLUTTER_DOUBLE_PREFIX = "VGhpcyBpcyB0aGUgcHJlZml4IGZvciBEb3VibGUu"

        private const val SCAN_DELAY_MS = 250L

        /** The sums often arrive from the bank after the screen has opened. */
        private const val SETTLED_DELAY_MS = 1500L

        /** Views of modern apps are nested much deeper than classic ones. */
        private const val MAX_DEPTH = 120
        private const val MAX_NODES = 3000
        private const val PENDING_TRANSFER_MS = 60_000L

        /** A receipt left open on the screen is read many times but recorded once. */
        private val receiptsSeenAt = mutableMapOf<String, Long>()

        // Pre-transaction alert rate limiting: amount -> timestamp
        private var lastPreTxAlertTime = 0L
        private var lastPreTxAlertAmount = 0.0
        private var userBypassedCapybaraTime = 0L
        private var userBypassedAmount = 0.0

        // Shadow balance cache: bankName -> lastBalance
        private val lastScrapedBalances = mutableMapOf<String, Double>()
        private val lastScrapedTimestamps = mutableMapOf<String, Long>()
        private const val BALANCE_SCRAPE_INTERVAL_MS = 30_000L // 30 seconds throttle for fresh balance sync

        @Volatile
        var isServiceRunning = false

        @Volatile
        var instance: MBankScreenAccessibilityService? = null

        fun dismissFloatingBubbleIfRunning() {
            instance?.let { service ->
                service.mainHandler.post { service.hideFloatingBubble() }
            }
        }
    }

    private var scheduledScan: Runnable? = null
    private var settledScan: Runnable? = null
    private var visitedNodes = 0
    private val mainHandler = Handler(Looper.getMainLooper())
    private var activeOverlayView: View? = null
    private var floatingBubbleView: View? = null
    private var bubbleParams: WindowManager.LayoutParams? = null
    private var quickEntrySheetView: View? = null
    private var quickEntryBank: String? = null
    private var socialBlockerOverlayView: View? = null
    private var lastSocialBlockTimestamp = 0L

    private data class PendingTransferIntent(val amount: Double, val packageName: String)

    private var activePendingTransfer: PendingTransferIntent? = null
    private var pendingTransferConfirmRunnable: Runnable? = null

    override fun onServiceConnected() {
        super.onServiceConnected()
        isServiceRunning = true
        instance = this
        Log.i(TAG, "MBankScreenAccessibilityService connected and ready")
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return

        try {
            val packageNameStr = event.packageName?.toString()?.lowercase(Locale.ROOT) ?: ""
            // Ignore events from our own application
            if (packageNameStr.isEmpty() ||
                packageNameStr == packageName.lowercase(Locale.ROOT) ||
                packageNameStr.contains("finance_management")
            ) {
                return
            }

            // Check Hardcore Social Media Blocker for overspending (Instagram, TikTok, YouTube, etc.)
            if (isBlockedSocialApp(packageNameStr)) {
                if (isSocialBlockerActive()) {
                    handleSocialAppBlocked(packageNameStr)
                    return
                }
            } else {
                if (socialBlockerOverlayView != null && !isTransientSystemPackage(packageNameStr)) {
                    mainHandler.post { dismissSocialBlockerOverlay() }
                }
            }

            // Ignore transient system UI packages (keyboard, system UI, biometric, launcher search)
            // so they don't hide the floating Capybara bubble while inside a banking app!
            if (isTransientSystemPackage(packageNameStr)) {
                return
            }

            // Check Messenger apps for transfer/debt mentions (e.g. "скинь 200 сом", "переведи 500")
            if (isMessengerApp(packageNameStr)) {
                mainHandler.post { hideFloatingBubble() }
                handleMessengerChatScan(event, packageNameStr)
                return
            }

            // Target bank apps or marketplaces
            if (!isTargetApp(packageNameStr)) {
                mainHandler.post { hideFloatingBubble() }
                return
            }

            // Shown only when the switch in the settings is on.
            BankPatternConfig.bankByPackage(packageNameStr)?.let {
                quickEntryBank = it.name
                showFloatingBubble()
            }

            // Fast intercept for user click on transfer action buttons (tr("Перевести"), "Оплатить", "Подтвердить")
            if (event.eventType == AccessibilityEvent.TYPE_VIEW_CLICKED) {
                handleViewClicked(event, packageNameStr)
                return
            }

            // A burst of events ends in one reading of the settled screen.
            if (scheduledScan == null) {
                val scan = Runnable {
                    scheduledScan = null
                    scanScreen(packageNameStr)
                }
                scheduledScan = scan
                mainHandler.postDelayed(scan, SCAN_DELAY_MS)
            }
            settledScan?.let { mainHandler.removeCallbacks(it) }
            settledScan = Runnable { scanScreen(packageNameStr, isSettled = true) }.also {
                mainHandler.postDelayed(it, SETTLED_DELAY_MS)
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error in onAccessibilityEvent: ${e.message}", e)
        }
    }

    private fun readScreen(pkg: String, source: AccessibilityNodeInfo? = null): List<String> {
        return readWindow(pkg, source) ?: emptyList()
    }

    /** Null when the bank is no longer on the screen. */
    private fun readWindow(pkg: String, source: AccessibilityNodeInfo? = null): List<String>? {
        fun isBank(node: AccessibilityNodeInfo?) = node?.packageName?.toString()?.lowercase(Locale.ROOT) == pkg
        // The active window may be the keyboard, the shade or another overlay.
        val root = rootInActiveWindow?.takeIf(::isBank)
            ?: windows.firstNotNullOfOrNull { window -> window.root?.takeIf(::isBank) }
            ?: source?.takeIf(::isBank)
            ?: return null
        visitedNodes = 0
        return mutableListOf<String>().also { extractVisibleTexts(root, it, 0, 400) }
    }

    private fun scanScreen(pkg: String, isSettled: Boolean = false) {
        try {
            val texts = readWindow(pkg)
            if (texts != null) {
                onScreenRead(pkg, texts)
            } else if (isSettled && rootInActiveWindow == null) {
                // The bank is open, but Android gives nothing of its window.
                logScreen(pkg, emptyList(), BankScreen.OTHER, isTaught = false)
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error reading the screen: ${e.message}", e)
        }
    }

    internal fun onScreenRead(pkg: String, texts: List<String>) {
        val screen = BankScreenParser.screenOf(texts)
        val taught = taughtBalance(pkg, texts, screen)
        logScreen(pkg, texts, screen, taught != null)
        if (texts.isEmpty()) return
        if (taught != null) {
            clearPendingTransfer()
            publishBalances(pkg, listOf(taught))
            return
        }

        // Shops are read only for the pause before a payment.
        if (!isTargetBankingApp(pkg)) {
            if (screen == BankScreen.PAYMENT_FORM) analyzePreTransactionCheckout(texts)
            return
        }
        when (screen) {
            BankScreen.RECEIPT -> analyzeReceiptScreen(texts, pkg)
            BankScreen.ACCOUNTS -> {
                clearPendingTransfer()
                analyzeDashboardBalances(texts, pkg)
            }
            BankScreen.PAYMENT_FORM -> analyzePreTransactionCheckout(texts)
            BankScreen.ERROR -> clearPendingTransfer()
            BankScreen.OTHER -> Unit
        }
    }

    /** The balance at the place the person has pointed to. */
    private fun taughtBalance(pkg: String, texts: List<String>, screen: BankScreen): ScreenAccount? {
        if (screen == BankScreen.RECEIPT || screen == BankScreen.PAYMENT_FORM) return null
        val bank = BankPatternConfig.bankByPackage(pkg)?.name ?: return null
        val balance = BalanceRules.of(this, bank)?.find(texts) ?: return null
        val digits = BankScreenParser.accounts(texts).firstOrNull { Math.abs(it.balance - balance) < 0.005 }?.digits
        return ScreenAccount(digits, balance)
    }

    private fun logScreen(pkg: String, texts: List<String>, screen: BankScreen, isTaught: Boolean) {
        val bank = BankPatternConfig.bankByPackage(pkg)?.name ?: return
        val result = when {
            // A bank may close its texts from other apps and leave a stray label.
            texts.size < 3 && texts.none { it.any(Char::isDigit) } -> "empty"
            isTaught -> "balance"
            screen == BankScreen.RECEIPT -> "receipt"
            screen != BankScreen.ACCOUNTS -> "other"
            BankScreenParser.accounts(texts).isNotEmpty() -> "balance"
            BankScreenParser.isBalanceHidden(texts) -> "hidden"
            else -> "no_balance"
        }
        ScreenReadLog.add(this, bank, pkg, texts, result)
    }

    private fun clearPendingTransfer() {
        pendingTransferConfirmRunnable?.let { mainHandler.removeCallbacks(it) }
        activePendingTransfer = null
    }

    private fun isTransientSystemPackage(pkg: String): Boolean {
        if (pkg.isEmpty()) return true
        val lower = pkg.lowercase(Locale.ROOT)
        return lower == "android" ||
                lower.contains("systemui") ||
                lower.contains("inputmethod") ||
                lower.contains("keyboard") ||
                lower.contains("latin") ||
                lower.contains("gboard") ||
                lower.contains("swiftkey") ||
                lower.contains("samsung.ime") ||
                lower.contains("biometric") ||
                lower.contains("credentials") ||
                lower.contains("autofill") ||
                lower.contains("permissioncontroller")
    }

    private fun isMessengerApp(pkg: String): Boolean {
        val lower = pkg.lowercase(Locale.ROOT)
        return lower.contains("whatsapp") ||
                lower.contains("telegram") ||
                lower.contains("challegram") ||
                lower.contains("plus.messenger") ||
                lower.contains("messaging") ||
                lower.contains("mms") ||
                lower.contains("sms")
    }

    private var lastMessengerScanTime = 0L
    private val scheduledDebtReminders = mutableMapOf<String, Long>()

    private fun handleMessengerChatScan(event: AccessibilityEvent, pkg: String) {
        val now = System.currentTimeMillis()
        if (now - lastMessengerScanTime < 600) return
        lastMessengerScanTime = now

        val rootNode = rootInActiveWindow ?: event.source ?: return
        val texts = mutableListOf<String>()
        visitedNodes = 0
        extractVisibleTexts(rootNode, texts, 0, 40)
        if (texts.isEmpty()) return

        // Pattern matching transfer/debt mentions like:
        // "скинь 200 сом", "скинь 200", "переведи 500 сом", "закинь 1000", "скинул 300 сом", "верни 200"
        val debtPattern = Pattern.compile(
            "(?:скинь|переведи|закинь|скинул|перевел|отправь|верни|одолжи|займи)\\s*(?:мне|нам|на\\s+мбанк|на\\s+mbank)?\\s*(\\d{1,5})(?!\\d)\\s*(?:сом|c|с|kgs)?",
            Pattern.CASE_INSENSITIVE
        )

        for (text in texts) {
            val matcher = debtPattern.matcher(Money.clean(text))
            if (matcher.find()) {
                val amountStr = matcher.group(1) ?: continue
                val amount = amountStr.toDoubleOrNull() ?: continue
                if (amount <= 0 || amount > 100_000) continue
                

                val matchedPhrase = matcher.group(0)?.trim() ?: "скинь $amountStr сом"
                val signature = "${amount.toInt()}_${matchedPhrase.lowercase(Locale.ROOT)}"

                // Rate-limit: don't schedule multiple alarms for the same phrase within 30 minutes
                val lastScheduled = scheduledDebtReminders[signature]
                if (lastScheduled != null && now - lastScheduled < 30 * 60 * 1000L) {
                    continue
                }
                scheduledDebtReminders[signature] = now

                Log.i(TAG, "Messenger debt/transfer detected: '$matchedPhrase' ($amount SOM). Scheduling 15-minute reminder.")

                // Schedule alarm in 15 minutes (900 seconds)
                try {
                    val alarmManager = getSystemService(Context.ALARM_SERVICE) as AlarmManager
                    val alarmId = (now % 100000).toInt() + 7000
                    val intent = Intent(this, AlarmReceiver::class.java).apply {
                        putExtra("id", alarmId)
                        putExtra("title", tr("Капибара помнит: {0} сом", amount.toInt()))
                        putExtra("body", tr("15 минут назад в переписке было: «{0}». Деньги пришли? Запишите в доходы или долг.", matchedPhrase))
                        putExtra("quick_action", "debt_reminder:${amount.toInt()}:$matchedPhrase")
                    }
                    val pendingIntent = PendingIntent.getBroadcast(
                        this,
                        alarmId,
                        intent,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                    )
                    val triggerAt = now + (15 * 60 * 1000L) // 15 minutes!
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pendingIntent)
                    } else {
                        alarmManager.setExact(AlarmManager.RTC_WAKEUP, triggerAt, pendingIntent)
                    }

                    // Scheduled reminder safely without intrusive toast interruption
                } catch (e: Exception) {
                    Log.e(TAG, "Failed to schedule messenger debt reminder: ${e.message}", e)
                }
                break
            }
        }
    }

    private fun isTargetApp(pkg: String): Boolean {
        return isTargetBankingApp(pkg) || isTargetMarketplaceApp(pkg)
    }

    private fun isTargetBankingApp(pkg: String): Boolean {
        return BankPatternConfig.isBankApp(pkg)
    }

    private fun isTargetMarketplaceApp(pkg: String): Boolean {
        return pkg.contains("wildberries") ||
                pkg.contains("ozon") ||
                pkg.contains("aliexpress") ||
                pkg.contains("glovo") ||
                pkg.contains("wolt") ||
                pkg.contains("yandex.taxi") ||
                pkg.contains("yango")
    }

    private fun extractVisibleTexts(
        node: AccessibilityNodeInfo?,
        result: MutableList<String>,
        depth: Int,
        maxNodes: Int
    ) {
        if (node == null || node.isPassword || result.size >= maxNodes || depth > MAX_DEPTH) return
        if (++visitedNodes > MAX_NODES) return

        val text = BankScreenParser.linesOf(node.text)
        // Pages of a pager that are not on the screen stay in the tree.
        val isVisible = node.isVisibleToUser
        // «с» and «₽» are often separate one-letter views.
        if (isVisible) result.addAll(text)

        val description = BankScreenParser.linesOf(node.contentDescription)
        if (isVisible && description != text) result.addAll(description.filter { it.length > 1 })

        for (i in 0 until node.childCount) {
            if (result.size >= maxNodes) break
            val child = try {
                node.getChild(i)
            } catch (e: Exception) {
                null
            }
            if (child != null) {
                extractVisibleTexts(child, result, depth + 1, maxNodes)
            }
        }
    }

    // =========================================================================
    // FEATURE 1: POST-TRANSACTION RECEIPT CAPTURE + SMART AUTOCATEGORIZATION
    // =========================================================================

    private fun handleViewClicked(event: AccessibilityEvent, pkg: String) {
        try {
            val clickedText = event.text?.joinToString(" ")?.ifBlank { null } ?: event.contentDescription?.toString() ?: ""
            val clicked = clickedText.lowercase(Locale.ROOT)
            if (BankPatternConfig.TRANSFER_ACTION_BUTTONS.none { clicked.contains(it) }) return

            val texts = readScreen(pkg, event.source)
            if (BankScreenParser.screenOf(texts) != BankScreen.PAYMENT_FORM) return
            val amount = BankScreenParser.typedAmount(texts)

            // Kept until the receipt appears, in case the receipt shows no sum.
            // Never recorded on its own: the person may still cancel.
            clearPendingTransfer()
            if (amount != null && isTargetBankingApp(pkg)) {
                activePendingTransfer = PendingTransferIntent(amount, pkg)
                pendingTransferConfirmRunnable = Runnable { activePendingTransfer = null }
                mainHandler.postDelayed(pendingTransferConfirmRunnable!!, PENDING_TRANSFER_MS)
                updateBubbleStatus("−${formatAmount(amount)} с", tr("Перевод"), isAlert = true)
            }
            offerPause(amount ?: 0.0)
        } catch (e: Exception) {
            Log.e(TAG, "Error in handleViewClicked: ${e.message}", e)
        }
    }

    private fun formatAmount(amount: Double): String =
        if (amount == Math.floor(amount)) "${amount.toLong()}" else String.format(Locale.US, "%.2f", amount)

    /** shared_preferences stores a Dart double as a prefixed string. */
    private fun getFlutterDouble(prefs: SharedPreferences, key: String, default: Double): Double {
        return when (val value = prefs.all[key]) {
            is String -> value.removePrefix(FLUTTER_DOUBLE_PREFIX).toDoubleOrNull() ?: default
            is Number -> value.toDouble()
            else -> default
        }
    }

    private fun analyzeReceiptScreen(texts: List<String>, pkg: String) {
        val pending = activePendingTransfer?.takeIf { it.packageName == pkg }
        clearPendingTransfer()

        val now = System.currentTimeMillis()
        if (BankScreenParser.isOldReceipt(texts, now)) return
        val receipt = BankScreenParser.receipt(texts, fallbackAmount = pending?.amount) ?: return

        val signature = "$pkg|${receipt.amount.amount}|${receipt.merchant}|${receipt.isIncome}"
        val seenAt = receiptsSeenAt.put(signature, now)
        receiptsSeenAt.values.removeAll { now - it > BankPatternConfig.DEFAULT_TTL_MS }
        if (seenAt != null && now - seenAt < BankPatternConfig.DEFAULT_TTL_MS) return

        val bank = BankPatternConfig.bankByPackage(pkg)?.name ?: return
        val name = receipt.merchant ?: if (receipt.isIncome) "Поступление" else if (receipt.isQr) "Оплата по QR" else "Платёж"
        val sum = "${if (receipt.isIncome) "+" else "−"}${formatAmount(receipt.amount.amount)} ${currencyLabel(receipt.amount.currency)}"
        val recorded = TransactionDeduplicationManager.getInstance(this).onUiTransactionCaptured(
            packageName = pkg,
            bank = bank,
            amount = receipt.amount.amount,
            currency = receipt.amount.currency,
            merchant = receipt.merchant,
            cardDigits = receipt.cardDigits,
            balanceAfter = receipt.balanceAfter,
            rawText = "$name: $sum",
            timestamp = now,
            isIncome = receipt.isIncome
        ) ?: return

        updateBubbleStatus(sum, tr("Записано"), isAlert = false)
        Log.i(TAG, "Receipt recorded: #${recorded.id}")
        if (!Island.willTell(this)) showToast("ARC Finance: ${tr(name)}, $sum")
    }

    private fun currencyLabel(currency: String) = if (currency == "KGS") "сом" else currency

    private fun showToast(text: String) {
        mainHandler.post {
            try {
                Toast.makeText(applicationContext, text, Toast.LENGTH_SHORT).show()
            } catch (_: Exception) {}
        }
    }

    // =========================================================================
    // FEATURE 2: PRE-TRANSACTION "CAPYBARA-FILTER" OVERLAY
    // =========================================================================

    private fun analyzePreTransactionCheckout(texts: List<String>) {
        val amount = BankScreenParser.typedAmount(texts) ?: return
        updateBubbleStatus("−${formatAmount(amount)} с", tr("Перевод?"), isAlert = true)
        offerPause(amount)
    }

    /** The question «is it worth it?» over the bank. 0 when the sum is unknown. */
    private fun offerPause(amount: Double) {
        val now = System.currentTimeMillis()
        if (now - userBypassedCapybaraTime < 30_000L) return

        val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val isEnabled = if (prefs.contains("flutter.arc_capybara_filter_enabled")) {
            prefs.getBoolean("flutter.arc_capybara_filter_enabled", true)
        } else {
            prefs.getBoolean("arc_capybara_filter_enabled", true)
        }
        if (!isEnabled) return

        val threshold = getFlutterDouble(prefs, "flutter.arc_capybara_filter_threshold", 50.0)
        if (amount > 0.0 && amount < threshold) return
        if (now - lastPreTxAlertTime < 25_000L && Math.abs(amount - lastPreTxAlertAmount) < 1.0) return
        lastPreTxAlertTime = now
        lastPreTxAlertAmount = amount

        val dreamGoal = prefs.getString("flutter.arc_active_dream_goal", null) ?: "свою цель"
        val remainingGoal = getFlutterDouble(prefs, "flutter.arc_active_dream_remaining", 0.0)
        mainHandler.post { showCapybaraOverlay(amount, dreamGoal, remainingGoal) }
    }

    private fun showCapybaraOverlay(amount: Double, dreamGoal: String, remainingGoal: Double) {
        try {
            dismissCapybaraOverlay()

            val windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager

            val rootLayout = FrameLayout(this).apply {
                setBackgroundColor(Color.parseColor("#99000000"))
                setOnClickListener {
                    dismissCapybaraOverlay()
                }
            }

            val cardContainer = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                val bg = GradientDrawable().apply {
                    setColor(Color.parseColor("#17353C"))
                    cornerRadius = dpToPx(20).toFloat()
                }
                background = bg
                setPadding(dpToPx(22), dpToPx(20), dpToPx(22), dpToPx(20))
                elevation = dpToPx(16).toFloat()
                isClickable = true
            }

            val cardParams = FrameLayout.LayoutParams(
                dpToPx(330),
                FrameLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                gravity = Gravity.CENTER
            }
            rootLayout.addView(cardContainer, cardParams)

            // 0. Capybara Avatar & Header
            val capyHeader = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                setPadding(0, 0, 0, dpToPx(10))
            }
            val capyAvatar = ImageView(this).apply {
                setImageResource(R.drawable.ic_capybara)
                setPadding(0, 0, dpToPx(10), 0)
            }
            capyHeader.addView(capyAvatar, LinearLayout.LayoutParams(dpToPx(58), dpToPx(48)))

            val tagAndTitle = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
            }
            val tagText = TextView(this).apply {
                text = "ARC Finance"
                setTextColor(Color.parseColor("#F0B04A"))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 10.5f)
                typeface = Typeface.DEFAULT_BOLD
            }
            tagAndTitle.addView(tagText)

            val titleText = TextView(this).apply {
                text = tr("Точно переводим?")
                setTextColor(Color.WHITE)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 19f)
                typeface = Typeface.DEFAULT_BOLD
                setPadding(0, dpToPx(2), 0, 0)
            }
            tagAndTitle.addView(titleText)
            capyHeader.addView(tagAndTitle)

            cardContainer.addView(capyHeader)

            // 3. Amount
            val amountText = TextView(this).apply {
                text = if (amount > 0.0) tr("Сумма: {0} сом", amount.toInt()) else tr("Внимание: перевод средств")
                setTextColor(Color.parseColor("#F0B04A"))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
                typeface = Typeface.DEFAULT_BOLD
                setPadding(0, dpToPx(2), 0, dpToPx(10))
            }
            cardContainer.addView(amountText)

            // 4. Mascot Philosophy Body
            val bodyText = TextView(this).apply {
                text = if (remainingGoal > 0) {
                    tr("До цели «{0}» осталось собрать {1} сом. Подождите 10 секунд и решите, нужна ли эта трата.", dreamGoal, remainingGoal.toInt())
                } else {
                    tr("Подождите 10 секунд и решите, нужна ли эта трата.")
                }
                setTextColor(Color.parseColor("#DCE8E8"))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
                setLineSpacing(dpToPx(3).toFloat(), 1.0f)
                setPadding(0, 0, 0, dpToPx(16))
            }
            cardContainer.addView(bodyText)

            // 5. Action Buttons (Horizontal)
            val btnRow = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                weightSum = 2.0f
            }

            // Button 1: Cancel & Go Back (Physically stops impulse purchase!)
            val btnCancel = Button(this).apply {
                isAllCaps = false
                text = tr("Подумать ещё")
                setTextColor(Color.parseColor("#0E2429"))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f)
                typeface = Typeface.DEFAULT_BOLD
                val btnBg = GradientDrawable().apply {
                    setColor(Color.parseColor("#EC7A68"))
                    cornerRadius = dpToPx(12).toFloat()
                }
                background = btnBg
                setOnClickListener {
                    dismissCapybaraOverlay()
                    // Perform back action to safely close checkout screen in banking app!
                    performGlobalAction(GLOBAL_ACTION_BACK)
                }
            }
            val btnCancelParams = LinearLayout.LayoutParams(0, dpToPx(44), 1.0f).apply {
                marginEnd = dpToPx(8)
            }
            btnRow.addView(btnCancel, btnCancelParams)

            // Button 2: Proceed Anyway
            val btnProceed = Button(this).apply {
                isAllCaps = false
                text = tr("Перевести")
                setTextColor(Color.parseColor("#DCE8E8"))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f)
                typeface = Typeface.DEFAULT_BOLD
                val btnBg = GradientDrawable().apply {
                    setColor(Color.parseColor("#21454D"))
                    cornerRadius = dpToPx(12).toFloat()
                }
                background = btnBg
                setOnClickListener {
                    userBypassedCapybaraTime = System.currentTimeMillis()
                    userBypassedAmount = amount
                    dismissCapybaraOverlay()
                }
            }
            val btnProceedParams = LinearLayout.LayoutParams(0, dpToPx(44), 1.0f)
            btnRow.addView(btnProceed, btnProceedParams)

            cardContainer.addView(btnRow)

            val layoutType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP_MR1) {
                WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            } else {
                @Suppress("DEPRECATION")
                WindowManager.LayoutParams.TYPE_PHONE
            }

            val params = WindowManager.LayoutParams(
                WindowManager.LayoutParams.MATCH_PARENT,
                WindowManager.LayoutParams.MATCH_PARENT,
                layoutType,
                WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
                        WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
                PixelFormat.TRANSLUCENT
            ).apply {
                gravity = Gravity.CENTER
            }

            try {
                windowManager.addView(rootLayout, params)
                activeOverlayView = rootLayout
            } catch (e: Exception) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    try {
                        params.type = WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
                        windowManager.addView(rootLayout, params)
                        activeOverlayView = rootLayout
                    } catch (e2: Exception) {
                        Log.e(TAG, "Fallback to TYPE_APPLICATION_OVERLAY also failed: ${e2.message}")
                    }
                }
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error displaying Capybara overlay: ${e.message}", e)
        }
    }

    private fun dismissCapybaraOverlay() {
        activeOverlayView?.let {
            try {
                val windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
                windowManager.removeView(it)
            } catch (_: Exception) {}
            activeOverlayView = null
        }
    }

    private fun dpToPx(dp: Float): Int {
        return TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            dp,
            resources.displayMetrics
        ).toInt()
    }

    private fun dpToPx(dp: Int): Int = dpToPx(dp.toFloat())

    // =========================================================================
    // FEATURE 3: SHADOW BALANCE SCRAPING
    // =========================================================================

    private fun analyzeDashboardBalances(texts: List<String>, pkg: String) {
        publishBalances(pkg, BankScreenParser.accounts(texts))
    }

    private fun publishBalances(pkg: String, accounts: List<ScreenAccount>) {
        val bank = BankPatternConfig.bankByPackage(pkg)?.name ?: return
        val now = System.currentTimeMillis()

        accounts.firstOrNull()?.let {
            updateBubbleStatus("${if (areSumsHidden()) "***" else formatAmount(it.balance)} с", it.digits?.let { d -> tr("Карта {0}", d) } ?: bank, isAlert = false)
        }

        val fresh = accounts.filter { account ->
            val key = "$bank|${account.digits}"
            val isSame = lastScrapedBalances[key]?.let { Math.abs(it - account.balance) < 0.005 } == true
            val isRecent = now - (lastScrapedTimestamps[key] ?: 0L) < BALANCE_SCRAPE_INTERVAL_MS
            if (isSame && isRecent) return@filter false
            lastScrapedBalances[key] = account.balance
            lastScrapedTimestamps[key] = now
            true
        }
        for (account in fresh) BankBalanceStore.publish(this, bank, account, now)
    }

    /** Queued for the next start of the app and sent to it if it is running. */
    private fun saveQuickSheetExpense(amount: Double, title: String, categoryId: String) {
        val now = System.currentTimeMillis()
        val event = JSONObject().apply {
            put("eventId", "sheet_$now")
            put("title", title)
            put("body", "−${formatAmount(amount)} сом")
            put("amount", amount)
            put("isIncome", false)
            put("categoryId", categoryId)
            // The sheet opens over a bank, so the money left that bank.
            put("bank", quickEntryBank)
            put("source", "quick_sheet")
            put("status", "CONFIRMED_UI")
            put("timestamp", now)
        }
        TransactionDeduplicationManager.getInstance(this).enqueue(event)
    }

    // =========================================================================
    // FEATURE 5: FLOATING CAPYBARA CHAT HEAD & QUICK ENTRY OVERLAY SHEET
    // =========================================================================

        private var bubbleStatusText: TextView? = null
    private var bubbleSubtitleText: TextView? = null
    private var bubbleContainer: FrameLayout? = null

    private fun updateBubbleStatus(status: String, subtitle: String? = null, isAlert: Boolean = false) {
        mainHandler.post {
            bubbleStatusText?.let { tv ->
                tv.text = status
                if (isAlert) {
                    tv.setTextColor(Color.parseColor("#EC7A68"))
                } else {
                    tv.setTextColor(Color.parseColor("#F0B04A"))
                }
            }
            bubbleSubtitleText?.let { sub ->
                if (subtitle != null) {
                    sub.text = subtitle
                    sub.visibility = View.VISIBLE
                    if (isAlert) {
                        sub.setTextColor(Color.parseColor("#EC7A68"))
                    } else {
                        sub.setTextColor(Color.parseColor("#9DB7BA"))
                    }
                } else {
                    sub.text = tr("Следит")
                    sub.visibility = View.VISIBLE
                    sub.setTextColor(Color.parseColor("#9DB7BA"))
                }
            }
            bubbleContainer?.let { container ->
                val bg = GradientDrawable().apply {
                    cornerRadius = dpToPx(24).toFloat()
                    setColor(Color.parseColor("#F517353C"))
                    val strokeColor = if (isAlert) Color.parseColor("#EC7A68") else Color.parseColor("#F0B04A")
                    setStroke(dpToPx(2.2f), strokeColor)
                }
                container.background = bg
            }
        }
    }

    private fun showFloatingBubble() {
        val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val isEnabled = if (prefs.contains("flutter.arc_floating_capy_enabled")) {
            prefs.getBoolean("flutter.arc_floating_capy_enabled", false)
        } else if (prefs.contains("arc_floating_capy_enabled")) {
            prefs.getBoolean("arc_floating_capy_enabled", false)
        } else {
            false // Disabled by default per user request to keep banking UI clean
        }
        if (!isEnabled) {
            if (floatingBubbleView != null) {
                mainHandler.post { hideFloatingBubble() }
            }
            return
        }

        if (floatingBubbleView != null) return

        try {
            val windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
            val bubbleWidth = dpToPx(74)
            val bubbleHeight = dpToPx(62)

            val layoutType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP_MR1) {
                WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            } else {
                @Suppress("DEPRECATION")
                WindowManager.LayoutParams.TYPE_PHONE
            }

            val params = WindowManager.LayoutParams(
                bubbleWidth,
                bubbleHeight,
                layoutType,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                        WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
                PixelFormat.TRANSLUCENT
            ).apply {
                gravity = Gravity.TOP or Gravity.START
                x = resources.displayMetrics.widthPixels - bubbleWidth - dpToPx(14)
                y = dpToPx(220)
            }
            bubbleParams = params

            val bubble = FrameLayout(this).apply {
                val bg = GradientDrawable().apply {
                    cornerRadius = dpToPx(22).toFloat()
                    setColor(Color.parseColor("#F517353C"))
                    setStroke(dpToPx(2.2f), Color.parseColor("#F0B04A"))
                }
                background = bg
                elevation = dpToPx(14).toFloat()
                setPadding(dpToPx(4), dpToPx(4), dpToPx(4), dpToPx(4))
            }
            bubbleContainer = bubble

            val capyContent = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                gravity = Gravity.CENTER
            }

            val capyIcon = TextView(this).apply {
                text = tr("Капибара")
                setTextColor(Color.parseColor("#F0B04A"))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 10.5f)
                typeface = Typeface.DEFAULT_BOLD
                gravity = Gravity.CENTER
            }
            val capyBadge = TextView(this).apply {
                text = tr("Следит")
                setTextColor(Color.parseColor("#9DB7BA"))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 8.5f)
                typeface = Typeface.DEFAULT_BOLD
                gravity = Gravity.CENTER
            }
            bubbleStatusText = capyIcon
            bubbleSubtitleText = capyBadge

            capyContent.addView(capyIcon)
            capyContent.addView(capyBadge)

            bubble.addView(
                capyContent,
                FrameLayout.LayoutParams(
                    FrameLayout.LayoutParams.MATCH_PARENT,
                    FrameLayout.LayoutParams.MATCH_PARENT
                ).apply {
                    gravity = Gravity.CENTER
                }
            )

            var initialX = 0
            var initialY = 0
            var initialTouchX = 0f
            var initialTouchY = 0f
            var isClick = true

            bubble.setOnTouchListener { _, event ->
                when (event.action) {
                    MotionEvent.ACTION_DOWN -> {
                        initialX = bubbleParams?.x ?: 0
                        initialY = bubbleParams?.y ?: 0
                        initialTouchX = event.rawX
                        initialTouchY = event.rawY
                        isClick = true
                        true
                    }
                    MotionEvent.ACTION_MOVE -> {
                        val dx = (event.rawX - initialTouchX).toInt()
                        val dy = (event.rawY - initialTouchY).toInt()
                        if (Math.abs(dx) > 12 || Math.abs(dy) > 12) {
                            isClick = false
                        }
                        bubbleParams?.x = initialX + dx
                        bubbleParams?.y = initialY + dy
                        try {
                            windowManager.updateViewLayout(bubble, bubbleParams)
                        } catch (_: Exception) {}
                        true
                    }
                    MotionEvent.ACTION_UP -> {
                        if (isClick) {
                            openQuickEntrySheet()
                        }
                        true
                    }
                    else -> false
                }
            }

            try {
                windowManager.addView(bubble, params)
                floatingBubbleView = bubble
            } catch (e: Exception) {
                Log.e(TAG, "Failed to add bubble with layoutType $layoutType: ${e.message}")
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    try {
                        params.type = WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
                        windowManager.addView(bubble, params)
                        floatingBubbleView = bubble
                    } catch (e2: Exception) {
                        Log.e(TAG, "Fallback to TYPE_APPLICATION_OVERLAY also failed: ${e2.message}")
                    }
                }
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error showing floating bubble: ${e.message}")
        }
    }

    private fun hideFloatingBubble() {
        floatingBubbleView?.let {
            try {
                val windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
                windowManager.removeView(it)
            } catch (_: Exception) {}
            floatingBubbleView = null
            bubbleContainer = null
            bubbleStatusText = null
            bubbleSubtitleText = null
        }
    }

    private fun openQuickEntrySheet() {
        if (quickEntrySheetView != null) return
        try {
            val windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager

            val rootLayout = FrameLayout(this).apply {
                setBackgroundColor(Color.parseColor("#80000000"))
                setOnClickListener {
                    dismissQuickEntrySheet()
                }
            }

            val sheet = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                val bg = GradientDrawable().apply {
                    setColor(Color.parseColor("#17353C"))
                    cornerRadius = dpToPx(20).toFloat()
                }
                background = bg
                setPadding(dpToPx(20), dpToPx(18), dpToPx(20), dpToPx(18))
                elevation = dpToPx(16).toFloat()
                isClickable = true
            }

            val sheetParams = FrameLayout.LayoutParams(
                dpToPx(320),
                FrameLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                gravity = Gravity.CENTER
            }
            rootLayout.addView(sheet, sheetParams)

            // Header row
            val headerRow = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
            }
            val titleText = TextView(this).apply {
                text = tr("Новый расход")
                setTextColor(Color.parseColor("#F0B04A"))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
                typeface = Typeface.DEFAULT_BOLD
            }
            headerRow.addView(titleText, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1.0f))

            val closeBtn = TextView(this).apply {
                text = tr("Закрыть")
                setTextColor(Color.parseColor("#9DB7BA"))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
                typeface = Typeface.DEFAULT_BOLD
                setPadding(dpToPx(8), dpToPx(4), dpToPx(8), dpToPx(4))
                setOnClickListener { dismissQuickEntrySheet() }
            }
            headerRow.addView(closeBtn)
            sheet.addView(headerRow)

            // Amount EditText
            val amountInput = EditText(this).apply {
                hint = tr("Сумма в сомах (например, 250)")
                setHintTextColor(Color.parseColor("#7A9699"))
                setTextColor(Color.WHITE)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
                typeface = Typeface.DEFAULT_BOLD
                inputType = InputType.TYPE_CLASS_NUMBER or InputType.TYPE_NUMBER_FLAG_DECIMAL
                val inputBg = GradientDrawable().apply {
                    setColor(Color.parseColor("#21454D"))
                    cornerRadius = dpToPx(12).toFloat()
                }
                background = inputBg
                setPadding(dpToPx(14), dpToPx(12), dpToPx(14), dpToPx(12))
            }
            sheet.addView(amountInput, LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                topMargin = dpToPx(12)
                bottomMargin = dpToPx(10)
            })

            // Quick Amount Chips
            val chipsScroll = HorizontalScrollView(this).apply {
                isHorizontalScrollBarEnabled = false
            }
            val chipsRow = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
            }
            val quickAmounts = listOf(50, 100, 200, 500, 1000)
            for (amt in quickAmounts) {
                val chip = Button(this).apply {
                    isAllCaps = false
                    text = "+$amt"
                    setTextColor(Color.parseColor("#F0B04A"))
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
                    typeface = Typeface.DEFAULT_BOLD
                    val chipBg = GradientDrawable().apply {
                        setColor(Color.parseColor("#21454D"))
                        cornerRadius = dpToPx(8).toFloat()
                    }
                    background = chipBg
                    setOnClickListener {
                        val currentVal = amountInput.text.toString().replace(',', '.').toDoubleOrNull() ?: 0.0
                        amountInput.setText(formatAmount(currentVal + amt))
                        amountInput.setSelection(amountInput.text.length)
                    }
                }
                chipsRow.addView(chip, LinearLayout.LayoutParams(dpToPx(60), dpToPx(34)).apply {
                    marginEnd = dpToPx(6)
                })
            }
            chipsScroll.addView(chipsRow)
            sheet.addView(chipsScroll)

            // Category Chips Row
            var selectedCategory = "cat_restaurants"
            val catRow = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                weightSum = 4.0f
                setPadding(0, dpToPx(10), 0, dpToPx(14))
            }
            val categories = listOf(
                Pair("Кафе", "cat_restaurants"),
                Pair("Еда", "cat_groceries"),
                Pair("Такси", "cat_transport"),
                Pair("Вещи", "cat_shopping")
            )
            val catButtons = mutableListOf<Button>()
            for ((catName, catId) in categories) {
                val catBtn = Button(this).apply {
                    isAllCaps = false
                    text = tr(catName)
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 10.5f)
                    typeface = Typeface.DEFAULT_BOLD
                    val isSelected = catId == selectedCategory
                    setTextColor(if (isSelected) Color.parseColor("#0E2429") else Color.parseColor("#9DB7BA"))
                    val btnBg = GradientDrawable().apply {
                        setColor(if (isSelected) Color.parseColor("#F0B04A") else Color.parseColor("#21454D"))
                        cornerRadius = dpToPx(8).toFloat()
                    }
                    background = btnBg
                    setOnClickListener {
                        selectedCategory = catId
                        for (b in catButtons) {
                            val active = (b.tag == selectedCategory)
                            b.setTextColor(if (active) Color.parseColor("#0E2429") else Color.parseColor("#9DB7BA"))
                            (b.background as? GradientDrawable)?.setColor(
                                if (active) Color.parseColor("#F0B04A") else Color.parseColor("#21454D")
                            )
                        }
                    }
                    tag = catId
                }
                catButtons.add(catBtn)
                catRow.addView(catBtn, LinearLayout.LayoutParams(0, dpToPx(36), 1.0f).apply {
                    marginEnd = dpToPx(4)
                })
            }
            sheet.addView(catRow)

            // Save Button
            val saveBtn = Button(this).apply {
                isAllCaps = false
                text = tr("Сохранить расход")
                setTextColor(Color.parseColor("#0E2429"))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 13.5f)
                typeface = Typeface.DEFAULT_BOLD
                val btnBg = GradientDrawable().apply {
                    setColor(Color.parseColor("#F0B04A"))
                    cornerRadius = dpToPx(12).toFloat()
                }
                background = btnBg
                setOnClickListener {
                    val enteredAmount = amountInput.text.toString().replace(',', '.').toDoubleOrNull()
                    if (enteredAmount != null && enteredAmount > 0) {
                        val catLabel = when (selectedCategory) {
                            "cat_restaurants" -> "Кафе"
                            "cat_groceries" -> "Продукты"
                            "cat_transport" -> "Такси"
                            else -> "Шоппинг"
                        }
                        saveQuickSheetExpense(enteredAmount, tr("Расход: {0}", tr(catLabel)), selectedCategory)
                        Toast.makeText(applicationContext, tr("Расход записан"), Toast.LENGTH_SHORT).show()
                        dismissQuickEntrySheet()
                    } else {
                        Toast.makeText(applicationContext, tr("Введите корректную сумму"), Toast.LENGTH_SHORT).show()
                    }
                }
            }
            sheet.addView(saveBtn, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dpToPx(44)))

            val layoutType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP_MR1) {
                WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            } else {
                @Suppress("DEPRECATION")
                WindowManager.LayoutParams.TYPE_PHONE
            }

            val params = WindowManager.LayoutParams(
                WindowManager.LayoutParams.MATCH_PARENT,
                WindowManager.LayoutParams.MATCH_PARENT,
                layoutType,
                WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
                PixelFormat.TRANSLUCENT
            ).apply {
                gravity = Gravity.CENTER
            }

            try {
                windowManager.addView(rootLayout, params)
                quickEntrySheetView = rootLayout
            } catch (e: Exception) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    try {
                        params.type = WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
                        windowManager.addView(rootLayout, params)
                        quickEntrySheetView = rootLayout
                    } catch (e2: Exception) {
                        Log.e(TAG, "Fallback to TYPE_APPLICATION_OVERLAY failed for sheet: ${e2.message}")
                    }
                }
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error opening quick entry sheet: ${e.message}")
        }
    }

    private fun dismissQuickEntrySheet() {
        quickEntrySheetView?.let {
            try {
                val windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
                windowManager.removeView(it)
            } catch (_: Exception) {}
            quickEntrySheetView = null
        }
    }

    // =========================================================================
    // FEATURE 6: HARDCORE SOCIAL MEDIA BLOCKER DICTATOR (OVERSPENDING ENFORCER)
    // =========================================================================

    private fun isBlockedSocialApp(pkg: String): Boolean {
        val lower = pkg.lowercase(Locale.ROOT)
        return lower.contains("instagram") ||
                lower.contains("musically") ||
                lower.contains("tiktok") ||
                lower.contains("trill") ||
                lower.contains("aweme") ||
                lower.contains("youtube") ||
                lower.contains("twitter") ||
                lower.contains("x.android") ||
                lower.contains("threads") ||
                lower.contains("facebook") ||
                lower.contains("snapchat") ||
                lower.contains("reddit") ||
                lower.contains("pinterest")
    }

    private fun isSocialBlockerActive(): Boolean {
        val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val isEnabled = if (prefs.contains("flutter.arc_social_blocker_enabled")) {
            prefs.getBoolean("flutter.arc_social_blocker_enabled", false)
        } else {
            prefs.getBoolean("arc_social_blocker_enabled", false)
        }
        if (!isEnabled) return false

        // Check if user snoozed the blocker
        val snoozeUntil = prefs.getLong("arc_social_blocker_snooze_until", 0L)
        if (System.currentTimeMillis() < snoozeUntil) {
            return false // Currently snoozed!
        }

        val mode = prefs.getString("flutter.arc_social_blocker_mode", null)
            ?: prefs.getString("arc_social_blocker_mode", "always") ?: "always"
        if (mode == "always") return true

        return if (prefs.contains("flutter.arc_social_blocker_active")) {
            prefs.getBoolean("flutter.arc_social_blocker_active", false)
        } else {
            prefs.getBoolean("arc_social_blocker_active", false)
        }
    }

    private fun getReadableSocialAppName(pkg: String): String {
        return when {
            pkg.contains("instagram") -> "Instagram"
            pkg.contains("tiktok") || pkg.contains("musically") || pkg.contains("trill") || pkg.contains("aweme") -> "TikTok"
            pkg.contains("youtube") -> "YouTube"
            pkg.contains("twitter") || pkg.contains("x.android") -> "X (Twitter)"
            pkg.contains("threads") -> "Threads"
            pkg.contains("facebook") -> "Facebook"
            pkg.contains("snapchat") -> "Snapchat"
            pkg.contains("reddit") -> "Reddit"
            else -> tr("Соцсеть")
        }
    }

    private fun handleSocialAppBlocked(pkg: String) {
        if (socialBlockerOverlayView != null) return // Already showing blocker overlay
        val now = System.currentTimeMillis()
        if (now - lastSocialBlockTimestamp < 1500) return
        lastSocialBlockTimestamp = now

        // Present the Capybara fullscreen blocker overlay window directly over the social media app
        mainHandler.post {
            showSocialBlockerOverlay(pkg)
        }
    }

    private fun showSocialBlockerOverlay(pkg: String) {
        if (socialBlockerOverlayView != null) return

        try {
            val windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val dreamGoal = prefs.getString("flutter.arc_blocker_dream_goal", null)
                ?: prefs.getString("arc_blocker_dream_goal", null)
                ?: "свою цель"
            val appName = getReadableSocialAppName(pkg)

            val rootLayout = FrameLayout(this).apply {
                setBackgroundColor(Color.parseColor("#B30E2429"))
                setOnClickListener {
                    dismissSocialBlockerOverlay() // Clicking outside dismisses overlay without closing app
                }
            }

            val card = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                val bg = GradientDrawable().apply {
                    setColor(Color.parseColor("#17353C"))
                    cornerRadius = dpToPx(24).toFloat()
                }
                background = bg
                setPadding(dpToPx(22), dpToPx(22), dpToPx(22), dpToPx(22))
                elevation = dpToPx(24).toFloat()
                isClickable = true
            }

            val cardParams = FrameLayout.LayoutParams(
                dpToPx(330),
                FrameLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                gravity = Gravity.CENTER
            }
            rootLayout.addView(card, cardParams)

            // 0. Capybara Avatar
            val avatarContainer = FrameLayout(this).apply {
                val aBg = GradientDrawable().apply {
                    shape = GradientDrawable.OVAL
                    setColor(Color.parseColor("#21454D"))
                }
                background = aBg
            }
            val capyIcon = ImageView(this).apply {
                setImageResource(R.drawable.ic_capybara)
                setPadding(dpToPx(8), dpToPx(8), dpToPx(8), dpToPx(8))
            }
            avatarContainer.addView(capyIcon, FrameLayout.LayoutParams(
                dpToPx(56),
                dpToPx(56)
            ).apply {
                gravity = Gravity.CENTER
            })
            card.addView(avatarContainer, LinearLayout.LayoutParams(
                dpToPx(56),
                dpToPx(56)
            ).apply {
                gravity = Gravity.CENTER_HORIZONTAL
                bottomMargin = dpToPx(10)
            })

            // 2. Title
            val titleText = TextView(this).apply {
                text = tr("Открыт {0}", appName)
                setTextColor(Color.WHITE)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 17f)
                typeface = Typeface.DEFAULT_BOLD
                gravity = Gravity.CENTER
            }
            card.addView(titleText, LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                bottomMargin = dpToPx(10)
            })

            // 3. Body
            val bodyText = TextView(this).apply {
                text = if (dreamGoal == "свою цель") {
                    tr("Закрыть приложение или посмотреть ещё немного?")
                } else {
                    tr("Вы просили напоминать о цели «{0}». Закрыть приложение или посмотреть ещё немного?", dreamGoal)
                }
                setTextColor(Color.parseColor("#DCE8E8"))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f)
                gravity = Gravity.CENTER
                setLineSpacing(dpToPx(2).toFloat(), 1.15f)
            }
            card.addView(bodyText, LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                bottomMargin = dpToPx(14)
            })

            // 4. Primary Action: ПРОДОЛЖИТЬ ПРОСМОТР (15 МИН)
            val snoozeBtn = Button(this).apply {
                isAllCaps = false
                text = tr("Ещё 15 минут")
                setTextColor(Color.BLACK)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
                typeface = Typeface.DEFAULT_BOLD
                val btnBg = GradientDrawable().apply {
                    setColor(Color.parseColor("#F0B04A"))
                    cornerRadius = dpToPx(12).toFloat()
                }
                background = btnBg
                setOnClickListener {
                    dismissSocialBlockerOverlay()
                    val snoozeMs = System.currentTimeMillis() + (15 * 60 * 1000L)
                    prefs.edit().putLong("arc_social_blocker_snooze_until", snoozeMs).apply()
                    try {
                        Toast.makeText(applicationContext, tr("Напомню через 15 минут"), Toast.LENGTH_SHORT).show()
                    } catch (_: Exception) {}
                }
            }
            card.addView(snoozeBtn, LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                dpToPx(44)
            ).apply {
                bottomMargin = dpToPx(8)
            })

            // 5. Action: ОТКЛЮЧИТЬ БЛОКИРАТОР
            val disableBtn = Button(this).apply {
                isAllCaps = false
                text = tr("Больше не напоминать")
                setTextColor(Color.parseColor("#F0B04A"))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 11.5f)
                typeface = Typeface.DEFAULT_BOLD
                val dBg = GradientDrawable().apply {
                    setColor(Color.parseColor("#21454D"))
                    cornerRadius = dpToPx(10).toFloat()
                }
                background = dBg
                setOnClickListener {
                    dismissSocialBlockerOverlay()
                    prefs.edit()
                        .putString("flutter.arc_social_blocker_mode", "off")
                        .putBoolean("arc_social_blocker_enabled", false)
                        .putBoolean("flutter.arc_social_blocker_enabled", false)
                        .putBoolean("arc_social_blocker_active", false)
                        .putBoolean("flutter.arc_social_blocker_active", false)
                        .apply()
                    try {
                        Toast.makeText(applicationContext, tr("Пауза в соцсетях выключена"), Toast.LENGTH_SHORT).show()
                    } catch (_: Exception) {}
                }
            }
            card.addView(disableBtn, LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                dpToPx(40)
            ).apply {
                bottomMargin = dpToPx(8)
            })

            // 6. Action: ЗАКРЫТЬ $appName
            val closeBtn = Button(this).apply {
                isAllCaps = false
                text = tr("Закрыть {0}", appName)
                setTextColor(Color.parseColor("#9DB7BA"))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
                typeface = Typeface.DEFAULT_BOLD
                val cBg = GradientDrawable().apply {
                    setColor(Color.TRANSPARENT)
                }
                background = cBg
                setOnClickListener {
                    dismissSocialBlockerOverlay()
                    performGlobalAction(GLOBAL_ACTION_HOME)
                }
            }
            card.addView(closeBtn, LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                dpToPx(36)
            ))

            val layoutType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP_MR1) {
                WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            } else {
                @Suppress("DEPRECATION")
                WindowManager.LayoutParams.TYPE_PHONE
            }

            val params = WindowManager.LayoutParams(
                WindowManager.LayoutParams.MATCH_PARENT,
                WindowManager.LayoutParams.MATCH_PARENT,
                layoutType,
                WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
                PixelFormat.TRANSLUCENT
            ).apply {
                gravity = Gravity.CENTER
            }

            try {
                windowManager.addView(rootLayout, params)
                socialBlockerOverlayView = rootLayout
            } catch (e: Exception) {
                Log.e(TAG, "Failed to add social blocker with layoutType $layoutType: ${e.message}")
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    try {
                        params.type = WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
                        windowManager.addView(rootLayout, params)
                        socialBlockerOverlayView = rootLayout
                    } catch (e2: Exception) {
                        Log.e(TAG, "Fallback to TYPE_APPLICATION_OVERLAY also failed: ${e2.message}")
                    }
                }
            }

            // If overlay view could not be attached (strict OEM restriction on Vivo/Xiaomi),
            // show a polite Toast instead of abruptly kicking the user to home screen!
            if (socialBlockerOverlayView == null) {
                Log.w(TAG, "Overlay blocked by OS. Showing warning toast without closing app.")
                try {
                    Toast.makeText(applicationContext, tr("Открыт {0}", appName), Toast.LENGTH_SHORT).show()
                } catch (_: Exception) {}
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error showing social blocker overlay: ${e.message}")
            try {
                Toast.makeText(applicationContext, tr("Помните о своей цели"), Toast.LENGTH_SHORT).show()
            } catch (_: Exception) {}
        }
    }

    private fun postSocialBlockerWarningNotification(appName: String, pullups: Int) {
        try {
            val notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
            val channelId = "arc_finance_blocker_channel"
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val channel = NotificationChannel(
                    channelId,
                    tr("ARC Блокиратор соцсетей"),
                    NotificationManager.IMPORTANCE_HIGH
                ).apply {
                    description = tr("Предупреждения блокировки приложений")
                    enableVibration(true)
                }
                notificationManager.createNotificationChannel(channel)
            }

            val arcIntent = Intent(this, MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                putExtra("quick_action", "workout_penalty")
            }
            val pendingIntent = PendingIntent.getActivity(
                this,
                9941,
                arcIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )

            val builder = NotificationCompat.Builder(this, channelId)
                .setSmallIcon(R.drawable.ic_stat_capybara)
                .setContentTitle(tr("{0} заблокирован", appName))
                .setContentText(tr("Сделайте {0} подтягиваний, чтобы снять паузу", pullups))
                .setStyle(NotificationCompat.BigTextStyle().bigText(tr("Сделайте {0} подтягиваний или 50 отжиманий, чтобы снять паузу.", pullups)))
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setAutoCancel(true)
                .setContentIntent(pendingIntent)

            notificationManager.notify(7771, builder.build())
        } catch (e: Exception) {
            Log.e(TAG, "Error posting social blocker notification: ${e.message}")
        }
    }

    private fun dismissSocialBlockerOverlay() {
        socialBlockerOverlayView?.let {
            try {
                val windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
                windowManager.removeView(it)
            } catch (_: Exception) {}
            socialBlockerOverlayView = null
        }
    }

    override fun onInterrupt() {
        Log.w(TAG, "MBankScreenAccessibilityService interrupted")
        dismissCapybaraOverlay()
        hideFloatingBubble()
        dismissQuickEntrySheet()
        dismissSocialBlockerOverlay()
    }

    override fun onDestroy() {
        Log.i(TAG, "MBankScreenAccessibilityService destroyed")
        mainHandler.removeCallbacksAndMessages(null)
        activePendingTransfer = null
        isServiceRunning = false
        instance = null
        dismissCapybaraOverlay()
        hideFloatingBubble()
        dismissQuickEntrySheet()
        dismissSocialBlockerOverlay()
        super.onDestroy()
    }
}
