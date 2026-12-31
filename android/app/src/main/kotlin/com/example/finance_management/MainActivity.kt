package com.example.finance_management

import org.json.JSONObject
import android.Manifest
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.speech.RecognizerIntent
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val WIDGET_CHANNEL = "com.example.finance_management/widget"
    private val NOTIFICATION_CHANNEL_ID = "arc_finance_channel"
    private val PERMISSION_REQUEST_CODE = 1001

    private var pendingQuickAction: String? = null
    private var sharedFile: String? = null
    private var sharedText: String? = null
    private var methodChannel: MethodChannel? = null
    private var isDartReady: Boolean = false
    private var bankReceiver: BroadcastReceiver? = null
    private val systemWindow = SystemWindow(this)
    private val files = FileAccess(systemWindow)
    private val phoneLock = PhoneLock(this, systemWindow)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        sanitizeFlutterSharedPreferences()
        createNotificationChannel()
        // A recreated activity gets the same intent again.
        if (savedInstanceState == null) handleIntent(intent)
        preloadWidgetFromCache()
    }

    private fun sanitizeFlutterSharedPreferences() {
        try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val allEntries = prefs.all
            val editor = prefs.edit()
            var modified = false
            for ((key, value) in allEntries) {
                if (value is Int) {
                    editor.remove(key)
                    editor.putLong(key, value.toLong())
                    modified = true
                } else if (value !is String && value !is Boolean && value !is Long && value !is Double && value !is Float) {
                    editor.remove(key)
                    modified = true
                }
            }
            if (modified) {
                editor.apply()
            }
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    private fun preloadWidgetFromCache() {
        try {
            WidgetStore.updateAll(this)
            QuickNote.restoreLine(this)
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    override fun onPause() {
        isInFront = false
        phoneLock.onPause()
        super.onPause()
    }

    override fun onResume() {
        super.onResume()
        isInFront = true
        phoneLock.onResume()
        sanitizeFlutterSharedPreferences()
        setupBankNotificationReceiver()
        tryRebindNotificationListener()
    }

    private fun tryRebindNotificationListener() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            try {
                if (isNotificationListenerPermissionGranted()) {
                    val component = ComponentName(this, MBankNotificationListenerService::class.java)
                    android.service.notification.NotificationListenerService.requestRebind(component)
                }
            } catch (_: Exception) {}
        }
    }

    @Deprecated("The only way a FlutterActivity gets the picked file")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (!systemWindow.onResult(requestCode, resultCode, data)) super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleIntent(intent)
        if (isDartReady) {
            sendPendingQuickAction()
        }
    }

    private fun handleIntent(intent: Intent?) {
        val action = intent?.getStringExtra("quick_action")
        if (action != null) {
            pendingQuickAction = action
        }
        // Only the file our own ShareActivity has copied is read.
        val file = intent?.getStringExtra(ShareActivity.EXTRA_FILE)
            ?.takeIf { java.io.File(it).canonicalPath.startsWith(java.io.File(cacheDir, "shared").canonicalPath) }
        val text = intent?.getStringExtra(ShareActivity.EXTRA_TEXT)
        if (file != null || text != null) {
            sharedFile = file
            sharedText = text
            if (isDartReady) methodChannel?.invokeMethod("onShared", null)
        }
    }

    /** A PDF comes with its words as well: it may be a statement of a bank. */
    private fun describe(context: Context, file: java.io.File): Map<String, Any?> {
        if (!TextReader.isPdf(file)) return ShareReading.describe(TextReader.read(context, file))
        var words = PdfWords.read(context, file)
        // A scan, or letters without their codes.
        if (words.none { word -> word.text.any(Char::isDigit) }) words = TextReader.words(context, file)
        return ShareReading.describe(PdfWords.textOf(words)) + ("words" to PdfWords.describe(words))
    }

    /** A folder may be in a cloud, so files are written away from the screen. */
    private fun away(result: MethodChannel.Result, work: () -> Any?) {
        Thread {
            val answer = runCatching(work)
            runOnUiThread {
                answer.fold({ result.success(it) }, { result.error("file_failed", it.message, null) })
            }
        }.start()
    }

    /** Recognition takes seconds, so it runs away from the screen. */
    private fun readShared(result: MethodChannel.Result) {
        val path = sharedFile
        val text = sharedText
        sharedFile = null
        sharedText = null
        if (path == null && text == null) return result.success(null)
        val context = applicationContext
        Thread {
            var reading: Map<String, Any?>? = null
            var error: String? = null
            try {
                reading = if (text != null) ShareReading.describe(text) else describe(context, java.io.File(path!!))
            } catch (_: LockedPdfException) {
                error = "locked"
            } catch (e: Throwable) {
                // A missing library and a lack of memory are errors, not exceptions.
                error = e.message ?: e.javaClass.simpleName
            } finally {
                path?.let { java.io.File(it).delete() }
            }
            runOnUiThread {
                if (error == null) result.success(reading) else result.error("read_failed", error, null)
            }
        }.start()
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val name = tr("ARC Finance Уведомления")
            val descriptionText = tr("Напоминания о расходах, Winter Arc и целях")
            val importance = NotificationManager.IMPORTANCE_HIGH
            val channel = NotificationChannel(NOTIFICATION_CHANNEL_ID, name, importance).apply {
                description = descriptionText
                enableLights(true)
                enableVibration(true)
            }
            val notificationManager: NotificationManager =
                getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            notificationManager.createNotificationChannel(channel)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        sanitizeFlutterSharedPreferences()
        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WIDGET_CHANNEL)
        methodChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getAppIcon" -> result.success(AppIcon.current(this))
                "setAppIcon" -> result.success(AppIcon.choose(this, call.argument<String>("name") ?: ""))
                "biometrics" -> result.success(phoneLock.biometrics())
                "askBiometrics" -> phoneLock.askBiometrics(
                    call.argument<String>("title") ?: "ARC Finance",
                    call.argument<String>("cancel") ?: "OK"
                ) { result.success(it) }
                "hasScreenLock" -> result.success(phoneLock.hasScreenLock())
                "askScreenLock" -> phoneLock.askScreenLock(call.argument<String>("title") ?: "ARC Finance") {
                    result.success(it)
                }
                "hideInRecents" -> {
                    phoneLock.hideInRecents(call.argument<Boolean>("isHidden") ?: false)
                    result.success(true)
                }
                "clientReady" -> {
                    isDartReady = true
                    sendPendingQuickAction()
                    result.success(true)
                }
                "hasShared" -> {
                    result.success(sharedFile != null || sharedText != null)
                }
                "readShared" -> {
                    readShared(result)
                }
                "pickStatement" -> {
                    files.open(arrayOf("application/pdf")) { uri ->
                        sharedFile = try {
                            uri?.let { FileAccess.copyToCache(this, it, "shared.pdf")?.absolutePath }
                        } catch (_: Exception) {
                            null
                        }
                        when {
                            uri == null -> result.success(null)
                            sharedFile == null -> result.error("read_failed", "too big", null)
                            else -> readShared(result)
                        }
                    }
                }
                // The QR code is found at once, the letters take seconds.
                "readReceiptQr" -> {
                    val file = java.io.File(call.argument<String>("path").orEmpty())
                    away(result) { ReceiptPhoto.qr(file) }
                }
                "readReceiptText" -> {
                    val file = java.io.File(call.argument<String>("path").orEmpty())
                    val context = applicationContext
                    away(result) { ReceiptPhoto.text(context, file) }
                }
                "saveFile" -> {
                    val bytes = call.argument<ByteArray>("bytes") ?: call.argument<String>("text").orEmpty().toByteArray()
                    files.create(
                        call.argument<String>("name") ?: "arc-finance.json",
                        call.argument<String>("type") ?: BackupFolder.TYPE
                    ) { uri ->
                        if (uri == null) return@create result.success(null)
                        away(result) {
                            BackupFolder.write(this, uri, bytes)
                            true
                        }
                    }
                }
                "shareFile" -> {
                    val isShown = runCatching {
                        SharedFiles.share(
                            this,
                            call.argument<String>("name") ?: "arc-finance",
                            call.argument<String>("type") ?: "*/*",
                            call.argument<ByteArray>("bytes") ?: ByteArray(0)
                        )
                    }.getOrDefault(false)
                    result.success(isShown)
                }
                "pickTextFile" -> {
                    // Some file managers do not know the type of a .json.
                    files.open(arrayOf("*/*")) { uri ->
                        if (uri == null) return@open result.success(null)
                        away(result) { FileAccess.copyToCache(this, uri, "backup.json")?.readText() ?: "" }
                    }
                }
                "offerQuickTile" -> QuickTileService.offer(this) { result.success(it) }
                "setQuickLine" -> {
                    QuickNote.setLine(this, call.arguments == true)
                    result.success(null)
                }
                "islandStatus" -> result.success(Island.status(this))
                "islandReport" -> result.success(Island.report(this))
                "tryIsland" -> result.success(Island.tryOut(this))
                "tryCategoryQuestion" -> result.success(Island.tryQuestion(this))
                "checkPhoneIsland" -> result.success(Island.checkPhone(this))
                "openPhoneIslandSettings" -> {
                    Island.openPhoneSettings(this)
                    result.success(null)
                }
                "openQuickRecord" -> {
                    startActivity(QuickRecordActivity.intent(this))
                    result.success(null)
                }
                "listen" -> {
                    val language = call.argument<String>("language") ?: "ru-RU"
                    val isOpen = systemWindow.ask(
                        Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                            .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                            .putExtra(RecognizerIntent.EXTRA_LANGUAGE, language)
                            .putExtra(RecognizerIntent.EXTRA_PROMPT, call.argument<String>("prompt"))
                    ) {
                        result.success(it?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull())
                    }
                    if (!isOpen) result.error("no_speech", null, null)
                }
                "pickBackupFolder" -> {
                    files.openFolder { uri ->
                        if (uri == null) return@openFolder result.success(null)
                        away(result) { BackupFolder.remember(this, uri) }
                    }
                }
                "writeBackup" -> {
                    val name = call.argument<String>("name").orEmpty()
                    val text = call.argument<String>("text").orEmpty()
                    val keep = call.argument<Int>("keep") ?: 5
                    away(result) { BackupFolder.write(this, name, text, keep) }
                }
                "getInitialQuickAction" -> {
                    val action = pendingQuickAction
                    pendingQuickAction = null
                    result.success(action)
                }
                "syncWidgetData" -> {
                    val balance = call.argument<String>("balance") ?: "0.00 сом"
                    val streak = call.argument<Int>("streak") ?: 0
                    val isWinterChecked = call.argument<Boolean>("isWinterChecked") ?: false
                    val accountName = call.argument<String>("accountName")
                    val todaySpent = call.argument<String>("todaySpent")
                    val quickButtons = call.argument<List<Map<String, Any>>>("quickButtons")
                    val lastCheckIn = call.argument<Number>("lastCheckIn")?.toLong()
                    val free = call.argument<Number>("free")?.toLong()
                    val until = call.argument<Number>("until")?.toLong()
                    val toSalary = call.argument<Boolean>("toSalary") ?: false
                    call.argument<Boolean>("isHidden")?.let { isHidden ->
                        getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                            .edit().putBoolean("flutter.arc_sums_hidden", isHidden).apply()
                    }
                    getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE).edit()
                        .putString(WidgetStore.KEY_TOTAL, call.argument<Number>("total")?.toString())
                        .putString(WidgetStore.KEY_SPENT, call.argument<Number>("spentToday")?.toString())
                        .apply()
                    updateWidgetData(balance, streak, isWinterChecked, lastCheckIn, accountName, todaySpent, quickButtons, free, until, toSalary)
                    WatchLink.push(this)
                    result.success(true)
                }
                "watchStatus" -> WatchLink.status(this) { result.success(it) }
                "requestNotificationPermission" -> {
                    requestRuntimeNotificationPermission()
                    result.success(hasNotificationPermission())
                }
                "hasNotificationPermission" -> {
                    result.success(hasNotificationPermission())
                }
                "showNativeNotification" -> {
                    val title = call.argument<String>("title") ?: "ARC Finance"
                    val body = call.argument<String>("body") ?: ""
                    showNotification(title, body)
                    result.success(true)
                }
                "scheduleRepeatingReminder" -> {
                    ReminderScheduler.schedule(
                        this,
                        ReminderScheduler.Reminder(
                            id = call.argument<Int>("id") ?: 101,
                            title = call.argument<String>("title") ?: "ARC Finance",
                            body = call.argument<String>("body") ?: "",
                            hour = call.argument<Int>("hour"),
                            skipIfWinterChecked = call.argument<Boolean>("skipIfWinterChecked") ?: false,
                            canReply = call.argument<Boolean>("canReply") ?: false
                        )
                    )
                    result.success(true)
                }
                "scheduleNotification" -> {
                    val id = call.argument<Int>("id") ?: 101
                    val title = call.argument<String>("title") ?: "ARC Finance"
                    val body = call.argument<String>("body") ?: ""
                    val delaySeconds = (call.argument<Number>("delaySeconds") ?: 60).toLong()
                    scheduleNotification(id, title, body, delaySeconds)
                    result.success(true)
                }
                "scheduleAt" -> {
                    ReminderScheduler.schedule(this, ReminderScheduler.Reminder(
                        id = call.argument<Int>("id") ?: 0,
                        title = call.argument<String>("title").orEmpty(),
                        body = call.argument<String>("body").orEmpty(),
                        hour = null,
                        skipIfWinterChecked = false,
                        at = call.argument<Number>("at")?.toLong(),
                        action = call.argument<String>("action")
                    ))
                    result.success(true)
                }
                "cancelScheduledNotification" -> {
                    val id = call.argument<Int>("id") ?: 101
                    ReminderScheduler.cancel(this, id)
                    result.success(true)
                }
                "pinWidget" -> {
                    val type = call.argument<String>("type") ?: "winter"
                    val success = pinWidgetToHomeScreen(type)
                    result.success(success)
                }
                "syncFloatingCapy" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    try {
                        val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                        prefs.edit()
                            .putBoolean("flutter.arc_floating_capy_enabled", enabled)
                            .putBoolean("arc_floating_capy_enabled", enabled)
                            .apply()
                        if (!enabled) {
                            MBankScreenAccessibilityService.dismissFloatingBubbleIfRunning()
                        }
                    } catch (e: Exception) {
                        e.printStackTrace()
                    }
                    result.success(true)
                }
                "isNotificationListenerEnabled" -> {
                    result.success(isNotificationListenerPermissionGranted())
                }
                "openNotificationListenerSettings" -> {
                    openNotificationListenerSettings()
                    result.success(true)
                }
                "openNotificationSettings" -> {
                    openAppNotificationSettings()
                    result.success(true)
                }
                "isAccessibilityServiceEnabled" -> {
                    result.success(accessibilityState() == "on")
                }
                "getAccessibilityState" -> {
                    result.success(accessibilityState())
                }
                "teachBalance" -> {
                    val bank = call.argument<String>("bank").orEmpty()
                    val rule = BalanceRule(
                        call.argument<String>("above").orEmpty(),
                        call.argument<String>("below").orEmpty()
                    )
                    BalanceRules.save(this, bank, rule)
                    result.success(true)
                }
                "forgetBalance" -> {
                    BalanceRules.forget(this, call.argument<String>("bank").orEmpty())
                    result.success(true)
                }
                "getTaughtBanks" -> {
                    result.success(BalanceRules.banks(this))
                }
                "getBankScreenLog" -> {
                    result.success(ScreenReadLog.read(this))
                }
                "getMissedNotes" -> {
                    result.success(MissedNotes.read(this))
                }
                "forgetMissedNote" -> {
                    MissedNotes.remove(this, call.argument<String>("eventId").orEmpty())
                    result.success(true)
                }
                "openAccessibilitySettings" -> {
                    openAccessibilitySettings()
                    result.success(true)
                }
                "canDrawOverlays" -> {
                    result.success(canDrawOverlays())
                }
                "requestOverlayPermission" -> {
                    requestOverlayPermission()
                    result.success(true)
                }
                "getPendingBankNotifications" -> {
                    result.success(getPendingBankNotificationsJson())
                }
                "clearPendingBankNotifications" -> {
                    clearPendingBankNotifications()
                    result.success(true)
                }
                "getPendingScrapedBalances" -> {
                    result.success(BankBalanceStore.pending(this))
                }
                "clearPendingScrapedBalances" -> {
                    BankBalanceStore.clear(this)
                    result.success(true)
                }
                "openBatterySettings" -> {
                    openBatterySettings()
                    result.success(true)
                }
                else -> {
                    result.notImplemented()
                }
            }
        }
        setupBankNotificationReceiver()
    }

    private fun hasNotificationPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS
            ) == PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
    }

    private fun requestRuntimeNotificationPermission() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            if (!hasNotificationPermission()) {
                ActivityCompat.requestPermissions(
                    this,
                    arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                    PERMISSION_REQUEST_CODE
                )
            }
        }
    }

    private fun updateWidgetData(
        balance: String,
        streak: Int = 0,
        isWinterChecked: Boolean = false,
        lastCheckIn: Long? = null,
        accountName: String? = null,
        todaySpent: String? = null,
        quickButtons: List<Map<String, Any>>? = null,
        free: Long? = null,
        until: Long? = null,
        toSalary: Boolean = false
    ) {
        try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val editor = prefs.edit()
                .putString("flutter.arc_widget_balance_display", balance)
                .putString("arc_widget_balance_display", balance)
                .putLong("flutter.arc_widget_winter_streak", streak.toLong())
                .putLong("arc_widget_winter_streak", streak.toLong())
                .putBoolean("flutter.arc_widget_winter_checked", isWinterChecked)
                .putBoolean("arc_widget_winter_checked", isWinterChecked)
                .putLong(WidgetStore.KEY_DAY, WidgetStore.dayNumber())
                .putLong(
                    WidgetStore.KEY_LAST_CHECK_IN,
                    lastCheckIn?.let { WidgetStore.dayNumber(it) } ?: -1L
                )

            if (free != null && until != null) {
                editor.putLong("flutter.${WidgetStore.KEY_FREE}", free)
                editor.putLong("flutter.${WidgetStore.KEY_UNTIL}", until)
                editor.putBoolean("flutter.${WidgetStore.KEY_TO_SALARY}", toSalary)
            }
            if (!accountName.isNullOrEmpty()) {
                editor.putString("flutter.arc_widget_account_name", accountName)
                editor.putString("arc_widget_account_name", accountName)
            }
            if (!todaySpent.isNullOrEmpty()) {
                editor.putString("flutter.arc_widget_today_spent", todaySpent)
                editor.putString("arc_widget_today_spent", todaySpent)
            }
            if (quickButtons != null) {
                for (i in 0 until 4) {
                    if (i < quickButtons.size) {
                        val b = quickButtons[i]
                        val title = b["title"] as? String ?: ""
                        val amount = (b["amount"] as? Number)?.toDouble() ?: 0.0
                        val cat = b["categoryId"] as? String ?: ""
                        editor.putString("arc_widget_btn_${i}_title", title)
                        editor.putString("flutter.arc_widget_btn_${i}_title", title)
                        editor.putFloat("arc_widget_btn_${i}_amount", amount.toFloat())
                        editor.putFloat("flutter.arc_widget_btn_${i}_amount", amount.toFloat())
                        editor.putString("arc_widget_btn_${i}_cat", cat)
                        editor.putString("flutter.arc_widget_btn_${i}_cat", cat)
                    }
                }
            }
            editor.apply()

            WidgetStore.updateAll(this)
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    private fun pinWidgetToHomeScreen(type: String): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val appWidgetManager = getSystemService(AppWidgetManager::class.java)
            if (appWidgetManager != null && appWidgetManager.isRequestPinAppWidgetSupported) {
                val provider = when (type) {
                    "finance" -> ComponentName(this, ArcFinanceWidgetProvider::class.java)
                    "capy" -> ComponentName(this, ArcCapyWidgetProvider::class.java)
                    "mini" -> ComponentName(this, ArcMiniWidgetProvider::class.java)
                    "daily" -> ComponentName(this, ArcDailyWidgetProvider::class.java)
                    "quick" -> ComponentName(this, ArcQuickWidgetProvider::class.java)
                    else -> ComponentName(this, ArcWinterWidgetProvider::class.java)
                }
                val successCallback = PendingIntent.getActivity(
                    this,
                    999,
                    Intent(this, MainActivity::class.java),
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
                return appWidgetManager.requestPinAppWidget(provider, null, successCallback)
            }
        }
        return false
    }

    private fun showNotification(title: String, body: String) {
        val intent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pendingIntent = PendingIntent.getActivity(
            this,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val builder = NotificationCompat.Builder(this, NOTIFICATION_CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_capybara)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setContentIntent(pendingIntent)
            .setAutoCancel(true)

        val notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        notificationManager.notify(System.currentTimeMillis().toInt(), builder.build())
    }

    private fun scheduleNotification(id: Int, title: String, body: String, delaySeconds: Long) {
        try {
            val alarmManager = getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val intent = Intent(this, AlarmReceiver::class.java).apply {
                putExtra("title", title)
                putExtra("body", body)
                putExtra("id", id)
            }
            val pendingIntent = PendingIntent.getBroadcast(
                this,
                id,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val triggerAt = System.currentTimeMillis() + (delaySeconds * 1000)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pendingIntent)
            } else {
                alarmManager.setExact(AlarmManager.RTC_WAKEUP, triggerAt, pendingIntent)
            }
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    private fun sendPendingQuickAction() {
        val action = pendingQuickAction
        if (action != null && isDartReady && methodChannel != null) {
            methodChannel?.invokeMethod("onQuickAction", action)
            pendingQuickAction = null
        }
    }

    private fun isNotificationListenerPermissionGranted(): Boolean {
        if (MBankNotificationListenerService.isListenerRunning) {
            return true
        }

        try {
            val enabledListeners = NotificationManagerCompat.getEnabledListenerPackages(this)
            if (enabledListeners.contains(packageName)) return true

            val flat = Settings.Secure.getString(contentResolver, "enabled_notification_listeners")
            if (flat != null && flat.contains(packageName)) return true

            return false
        } catch (e: Exception) {
            return false
        }
    }

    private fun openNotificationListenerSettings() {
        try {
            val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP_MR1) {
                Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
            } else {
                Intent("android.settings.ACTION_NOTIFICATION_LISTENER_SETTINGS")
            }
            intent.flags = Intent.FLAG_ACTIVITY_NEW_TASK
            startActivity(intent)
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    private fun openAppNotificationSettings() {
        try {
            val intent = Intent()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                intent.action = Settings.ACTION_APP_NOTIFICATION_SETTINGS
                intent.putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
            } else {
                intent.action = "android.settings.APP_NOTIFICATION_SETTINGS"
                intent.putExtra("app_package", packageName)
                intent.putExtra("app_uid", applicationInfo.uid)
            }
            intent.flags = Intent.FLAG_ACTIVITY_NEW_TASK
            startActivity(intent)
        } catch (e: Exception) {
            openNotificationListenerSettings()
        }
    }

    /**
     * "on", "off", or "stuck": switched on in the settings, but Android has not
     * started the service. That happens after an update or a forced stop.
     */
    private fun accessibilityState(): String {
        if (MBankScreenAccessibilityService.isServiceRunning) return "on"
        val enabled = try {
            Settings.Secure.getString(contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES)
        } catch (_: Exception) {
            null
        }
        val service = ComponentName(this, MBankScreenAccessibilityService::class.java)
        val isOn = enabled.orEmpty().split(':').any { ComponentName.unflattenFromString(it) == service }
        return if (isOn) "stuck" else "off"
    }

    private fun openAccessibilitySettings() {
        try {
            val intent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK
            }
            startActivity(intent)
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    private fun getPendingBankNotificationsJson(): String {
        return try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            prefs.getString("flutter.arc_pending_bank_notifications", null)
                ?: prefs.getString("arc_pending_bank_notifications", null)
                ?: "[]"
        } catch (e: Exception) {
            "[]"
        }
    }

    private fun clearPendingBankNotifications() {
        try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            prefs.edit()
                .putString("flutter.arc_pending_bank_notifications", "[]")
                .putString("arc_pending_bank_notifications", "[]")
                .apply()
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    private fun canDrawOverlays(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Settings.canDrawOverlays(this)
        } else {
            true
        }
    }

    private fun requestOverlayPermission() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            try {
                val intent = Intent(
                    Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                    android.net.Uri.parse("package:$packageName")
                ).apply {
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK
                }
                startActivity(intent)
            } catch (e: Exception) {
                e.printStackTrace()
            }
        }
    }

    /** The services send the same JSON that they put into the queue. */
    private fun eventOf(intent: Intent): Map<String, Any?>? {
        val json = JSONObject(intent.getStringExtra("event") ?: return null)
        return json.keys().asSequence().associateWith { key -> json.get(key).takeUnless { it == JSONObject.NULL } }
    }

    private fun setupBankNotificationReceiver() {
        if (bankReceiver != null) return
        bankReceiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                val event = intent?.let(::eventOf) ?: return
                when (intent.action) {
                    TransactionDeduplicationManager.ACTION_TRANSACTION_EVENT ->
                        methodChannel?.invokeMethod("onBankNotificationReceived", event)
                    BankBalanceStore.ACTION ->
                        methodChannel?.invokeMethod("onBankBalanceScraped", event)
                }
            }
        }
        val filter = IntentFilter().apply {
            addAction(TransactionDeduplicationManager.ACTION_TRANSACTION_EVENT)
            addAction(BankBalanceStore.ACTION)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(bankReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(bankReceiver, filter)
        }
    }

    private fun openBatterySettings() {
        try {
            val powerManager = getSystemService(Context.POWER_SERVICE) as? android.os.PowerManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && powerManager != null && !powerManager.isIgnoringBatteryOptimizations(packageName)) {
                try {
                    val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                        data = Uri.parse("package:$packageName")
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    startActivity(intent)
                    return
                } catch (_: Exception) {}
            }

            val intent = Intent().apply {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    action = Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS
                } else {
                    action = Settings.ACTION_APPLICATION_DETAILS_SETTINGS
                    data = Uri.parse("package:$packageName")
                }
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
        } catch (_: Exception) {
            try {
                val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.parse("package:$packageName")
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(intent)
            } catch (_: Exception) {}
        }
    }

    override fun onDestroy() {
        bankReceiver?.let {
            try {
                unregisterReceiver(it)
            } catch (e: Exception) {}
            bankReceiver = null
        }
        super.onDestroy()
    }

    companion object {
        /** The app itself shows what was recorded, the island is for the other times. */
        @Volatile
        var isInFront = false
            private set
    }
}
