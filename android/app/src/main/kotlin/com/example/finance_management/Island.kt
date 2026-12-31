package com.example.finance_management

import android.annotation.SuppressLint
import android.app.KeyguardManager
import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.graphics.PixelFormat
import android.graphics.Rect
import android.graphics.RectF
import android.hardware.display.DisplayManager
import android.net.Uri
import android.media.AudioManager
import android.media.AudioPlaybackConfiguration
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.util.Log
import android.view.Display
import android.view.DisplayCutout
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.WindowManager
import android.view.accessibility.AccessibilityManager
import androidx.annotation.RequiresApi
import org.json.JSONObject

/**
 * Tells about a recorded payment at the camera. Detects native and active Dynamic
 * Islands on the phone (Android 16 Live Updates / Samsung Now Bar, Xiaomi HyperOS
 * Super Island / Focus Notifications, or an active Dynamic Island listener such as
 * dynamicSpot). When the phone has no accessible Dynamic Island—or refuses the
 * notification—ARC Finance creates and animates its own new island.
 */
object Island {
    private const val TAG = "Island"
    private const val KEY_ON = "flutter.arc_island"
    /** What the person said after the check: whether the sum was in the island of the phone. */
    private const val KEY_SEEN = "flutter.arc_island_seen"
    /** Set when the phone promised its island and did not give it. */
    private const val KEY_REFUSED = "arc_island_refused"

    /** The hole for the camera, when the person has set it by hand, in dp. */
    private const val KEY_HOLE = "flutter.arc_island_hole"
    private const val KEY_SHIFT = "flutter.arc_island_shift"

    private const val CARD_MS = 5_000
    private const val STRIP_MS = 6_000L
    /** A question waits longer: it has to be read and answered. */
    private const val QUESTION_MS = 10_000
    private const val QUESTION_STRIP_MS = 15_000L
    /** The answer has been given, there is only its confirmation to see. */
    private const val CHOSEN_MS = 3_500
    private const val SYSTEM_MS = 12_000L
    /** So long the phone thinks whether to take the notification into its island. */
    private const val ANSWER_MS = 400L
    /** Time to leave the app: a phone may keep its island empty while the app is open. */
    private const val CHECK_MS = 4_000L

    private val main = Handler(Looper.getMainLooper())
    private var view: IslandView? = null
    private var windows: WindowManager? = null
    /** The payment in the island of the app. */
    private var shown: PaymentNote? = null
    /** The last one told, wherever it was. */
    private var latest: PaymentNote? = null
    private val shrink = Runnable { view?.let { turnToStrip(it) } }
    private val leave = Runnable { hide() }

    private fun prefs(context: Context) =
        context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

    fun isOn(context: Context) = prefs(context).all[KEY_ON] != false

    /** The colour chosen in the app. */
    private fun color(context: Context) =
        (prefs(context).all["flutter.arc_island_color"] as? Number)?.toInt() ?: IslandView.HONEY

    /** Null until the island of the phone has been checked. */
    private fun seen(context: Context) = prefs(context).all[KEY_SEEN] as? Boolean

    private fun notifications(context: Context) =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    // ---- Native & active Dynamic Island detection ----

    private fun isAndroidLiveOpen(context: Context): Boolean =
        Build.VERSION.SDK_INT >= 36 && runCatching {
            notifications(context).canPostPromotedNotifications()
        }.getOrDefault(false)

    /** Xiaomi HyperOS Focus Notification / Super Island protocol (2 = Focus V2, 3+ = Super Island). */
    private fun hyperFocusProtocol(context: Context): Int {
        val protocol = runCatching {
            Settings.System.getInt(context.contentResolver, "notification_focus_protocol", 0)
        }.getOrDefault(0)
        if (protocol > 0) return protocol
        return if (systemProperty("persist.sys.feature.island").equals("true", ignoreCase = true)) 3 else 0
    }

    private fun hasHyperIsland(context: Context): Boolean = hyperFocusProtocol(context) >= 2

    /** Queries Xiaomi SystemUI whether this package is permitted to show Focus / Super Island capsules. */
    private fun isHyperIslandOpen(context: Context): Boolean = hasHyperIsland(context) && runCatching {
        val extras = Bundle().apply { putString("package", context.packageName) }
        val reply = context.contentResolver.call(
            Uri.parse("content://miui.statusbar.notification.public"),
            "canShowFocus",
            null,
            extras
        )
        reply?.getBoolean("canShowFocus", false) == true
    }.getOrDefault(false)

    /** Checks whether a dedicated Dynamic Island service (e.g. dynamicSpot, HyperBridge) is active. */
    private fun hasExternalDynamic(context: Context): Boolean = runCatching {
        val listeners = Settings.Secure.getString(context.contentResolver, "enabled_notification_listeners")
        val a11y = Settings.Secure.getString(context.contentResolver, "enabled_accessibility_services")
        hasExternalDynamicService(listeners, context.packageName) ||
            hasExternalDynamicService(a11y, context.packageName)
    }.getOrDefault(false)

    @SuppressLint("PrivateApi")
    private fun systemProperty(key: String): String = runCatching {
        val cls = Class.forName("android.os.SystemProperties")
        cls.getMethod("get", String::class.java, String::class.java).invoke(null, key, "") as? String ?: ""
    }.getOrDefault("")

    private fun isPhoneIslandOpen(context: Context): Boolean =
        isAndroidLiveOpen(context) || isHyperIslandOpen(context) || VivoIsland.isHere || hasExternalDynamic(context)

    private fun isTrustedNative(context: Context): Boolean =
        isGoogle || isHyperIslandOpen(context) || hasExternalDynamic(context)

    private fun canDraw(context: Context) =
        MBankScreenAccessibilityService.instance != null || Settings.canDrawOverlays(context)

    /** For the settings: whose island is used and what is missing. */
    fun status(context: Context): Map<String, Any> = mapOf(
        "phone" to isPhoneUsed(context),
        "open" to isPhoneIslandOpen(context),
        "refused" to prefs(context).getBoolean(KEY_REFUSED, false),
        "canDraw" to canDraw(context),
        "settings" to (phoneSettings(context) != null),
        "vivo" to VivoIsland.isHere
    )

    /** The page where live / focus notifications of the app are allowed, if the phone has one. */
    private fun phoneSettings(context: Context): Intent? {
        if (Build.VERSION.SDK_INT >= 36) {
            val promotion = Intent(Settings.ACTION_APP_NOTIFICATION_PROMOTION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                .takeIf { it.resolveActivity(context.packageManager) != null }
            if (promotion != null) return promotion
        }
        if (hasHyperIsland(context)) {
            return Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                .takeIf { it.resolveActivity(context.packageManager) != null }
        }
        return null
    }

    fun openPhoneSettings(context: Context) {
        try {
            phoneSettings(context)?.let { context.startActivity(it) }
        } catch (e: Exception) {
            Log.w(TAG, "No page for live notifications: ${e.message}")
        }
    }

    /** Whether a payment recorded now is told by an island, so that nothing else has to. */
    fun willTell(context: Context) = isOn(context) &&
        if (isPhoneUsed(context)) seen(context) == true || isTrustedNative(context) else canShowNow(context)

    private val isGoogle get() = Build.MANUFACTURER.equals("Google", ignoreCase = true)

    private fun isPhoneUsed(context: Context) = isPhoneIslandChosen(
        isOpen = isPhoneIslandOpen(context) && !prefs(context).getBoolean(KEY_REFUSED, false),
        seen = seen(context),
        isGoogle = isGoogle,
        // vivo lets in only the apps it has approved: not without having been seen there.
        canDraw = canDraw(context) || VivoIsland.isHere,
        isTrustedNative = isTrustedNative(context)
    )

    /** Tells about [payment]; uses the phone's Dynamic Island if available, otherwise creates a new one. */
    fun tell(context: Context, payment: PaymentNote) = main.post {
        val app = context.applicationContext
        latest = payment
        if (!isOn(app)) return@post post(app, payment.id, payment.notification(app).build())
        if (isPhoneUsed(app)) return@post tellThroughNative(app, payment, fallbackToOwn = true)
        val isShown = canShowNow(app) && show(app, payment)
        post(app, payment.id, payment.notification(app).setSilent(isShown).build())
    }

    /** The same payment with something new: its category, or the question about it. */
    fun update(context: Context, payment: PaymentNote) {
        main.post {
            val app = context.applicationContext
            if (latest?.id == payment.id) latest = payment
            view?.takeIf { shown?.id == payment.id && !it.isUndone }?.let { island ->
                shown = payment
                island.show(payment.forIsland(app))
                if (payment.isAsked || payment.isAnswered) island.tell()
                turnToCard(island)
            }
            // Undone or swiped away: do not bring it back.
            val now = posted(app, payment.id) ?: return@post
            val plain = payment.notification(app).setSilent(true).build()
            val isInAndroidLive = Build.VERSION.SDK_INT >= 36 && isAndroidLiveOpen(app) &&
                now.flags and Notification.FLAG_ONGOING_EVENT != 0
            val updated = when {
                isInAndroidLive -> promoted(app, plain, payment.forIsland(app)).also { attachMaker(app, it, payment.forIsland(app), isUpdate = true) }
                hasMakerIsland(app) && now.flags and Notification.FLAG_ONGOING_EVENT != 0 ->
                    payment.notification(app)
                        .setOngoing(true)
                        .setAutoCancel(false)
                        .setSilent(true)
                        .setTimeoutAfter(60_000)
                        .build()
                        .also { attachMaker(app, it, payment.forIsland(app), isUpdate = true) }
                else -> plain
            }
            post(app, payment.id, updated)
        }
    }

    /** The record was taken back somewhere else. */
    fun dropped(id: Int) {
        main.post { if (shown?.id == id) hide() }
    }

    private fun sample(app: Context) =
        PaymentNote(id = SAMPLE_ID, eventId = "", sum = "−1 250 сом", title = app.tr("Кафе"))

    /** What the app would say about a sample: nothing of it is recorded. */
    private fun understand(app: Context, sample: PaymentNote, amount: Int, category: String?, then: (PaymentNote) -> Unit) {
        val event = JSONObject()
            .put("source", "sample").put("merchant", sample.title).put("amount", amount).put("category", category)
        PhraseRecorder.categoryOf(app, event) { answer -> answer?.let { then(sample.understood(it, mayAsk = true)) } }
    }

    /** From the settings: shows the sample in the native island if used, or creates our own new one. */
    fun tryOut(context: Context): Boolean {
        val app = context.applicationContext
        if (isPhoneUsed(app)) return scheduleNativeSample(app, sample(app), fallbackToOwn = true)
        val sample = sample(app)
        if (!canDraw(app) || !show(app, sample)) return false
        main.postDelayed({ understand(app, sample, 1250, "cat_restaurants") { update(app, it) } }, ANSWER_MS)
        return true
    }

    /** The same with the question about the category. */
    fun tryQuestion(context: Context): Boolean {
        val app = context.applicationContext
        val isPhone = isPhoneUsed(app)
        if (!isPhone && !canDraw(app)) return false
        val sample = sample(app).copy(sum = "−500 сом", title = app.tr("Айбек Б."))
        understand(app, sample, 500, null) {
            if (isPhone) scheduleNativeSample(app, it, fallbackToOwn = true) else show(app, it)
        }
        return true
    }

    /** Sends a sample strictly to the island of the phone to verify whether the phone displays it. */
    fun checkPhone(context: Context, payment: PaymentNote = sample(context.applicationContext)): Boolean {
        val app = context.applicationContext
        return scheduleNativeSample(app, payment, fallbackToOwn = false)
    }

    private fun scheduleNativeSample(app: Context, payment: PaymentNote, fallbackToOwn: Boolean): Boolean {
        if (!isPhoneIslandOpen(app)) {
            return if (fallbackToOwn) canDraw(app) && show(app, payment) else false
        }
        // The phone may have changed its mind since the last time.
        prefs(app).edit().putBoolean(KEY_REFUSED, false).apply()
        main.postDelayed({
            latest = payment
            tellThroughNative(app, payment, fallbackToOwn)
        }, CHECK_MS)
        return true
    }

    private const val SAMPLE_ID = 7450

    private fun post(context: Context, id: Int, notification: Notification) {
        try {
            notifications(context).notify(id, notification)
        } catch (e: Exception) {
            Log.e(TAG, "The notification was not posted: ${e.message}")
        }
    }

    // ---- The island of the phone (Android 16 Live Updates / HyperOS Super Island / External) ----

    private fun posted(context: Context, id: Int) = runCatching {
        notifications(context).activeNotifications.firstOrNull { it.id == id }?.notification
    }.getOrNull()

    private fun tellThroughNative(app: Context, payment: PaymentNote, fallbackToOwn: Boolean) {
        when {
            Build.VERSION.SDK_INT >= 36 && isAndroidLiveOpen(app) ->
                tellThroughAndroidLive(app, payment, fallbackToOwn)
            hasMakerIsland(app) ->
                tellThroughMakerIsland(app, payment, fallbackToOwn)
            hasExternalDynamic(app) ->
                post(app, payment.id, payment.notification(app).build())
            else -> {
                val isShown = fallbackToOwn && canShowFallback(app, payment) && show(app, payment)
                post(app, payment.id, payment.notification(app).setSilent(isShown).build())
            }
        }
    }

    private fun canShowFallback(app: Context, payment: PaymentNote): Boolean =
        if (payment.isSample) canDraw(app) && isScreenUnlocked(app) else canShowNow(app)

    @RequiresApi(36)
    private fun tellThroughAndroidLive(app: Context, payment: PaymentNote, fallbackToOwn: Boolean) {
        val id = payment.id
        /** Its category may have been added meanwhile. */
        fun now() = latest?.takeIf { it.id == id } ?: payment
        val islandNote = payment.forIsland(app)
        val candidate = promoted(app, payment.notification(app).build(), islandNote).also {
            attachMaker(app, it, islandNote)
        }
        post(app, id, candidate)
        main.postDelayed({
            val note = posted(app, id)
            if (note == null) {
                if (fallbackToOwn && canShowFallback(app, now())) show(app, now())
                return@postDelayed
            }
            // vivo does not say whether it has taken it: the person is asked.
            val isTaken = note.flags and Notification.FLAG_PROMOTED_ONGOING != 0 || hasMakerIsland(app)
            prefs(app).edit().putBoolean(KEY_REFUSED, !isTaken).apply()
            if (!isTaken) {
                // It must not stay as a notification that cannot be swiped away; fall back to our own island.
                val isShown = fallbackToOwn && canShowFallback(app, now()) && show(app, now())
                post(app, id, now().notification(app).setOngoing(false).setAutoCancel(true).setSilent(true).build())
                if (!isShown && !payment.isSample) Log.i(TAG, "Phone refused promoted notification; posted standard one")
            }
        }, ANSWER_MS)
        fun release() {
            // Undone or swiped away meanwhile: do not bring it back.
            val note = posted(app, id) ?: return
            if (note.flags and Notification.FLAG_ONGOING_EVENT != 0) {
                // The maker asks not to repeat its island as a usual notification: the payment is in the app.
                if (VivoIsland.isHere) return notifications(app).cancel(id)
                post(app, id, now().notification(app).setOngoing(false).setAutoCancel(true).setSilent(true).build())
            }
        }
        main.postDelayed({ if (now().isAsked) main.postDelayed(::release, SYSTEM_MS) else release() }, SYSTEM_MS)
    }

    private fun hasMakerIsland(context: Context) = isHyperIslandOpen(context) || VivoIsland.isHere

    /** What the makers want in a notification besides the rules of Android. */
    private fun attachMaker(app: Context, notification: Notification, note: IslandNote, isUpdate: Boolean = false) {
        if (isHyperIslandOpen(app)) attachHyperIslandExtras(notification, note, hyperFocusProtocol(app))
        if (VivoIsland.isHere) VivoIsland.attach(app, notification, note, isUpdate)
    }

    /** Posts a notification for the island of Xiaomi or vivo and falls back if dropped. */
    private fun tellThroughMakerIsland(app: Context, payment: PaymentNote, fallbackToOwn: Boolean) {
        val id = payment.id
        fun now() = latest?.takeIf { it.id == id } ?: payment
        val islandNote = payment.forIsland(app)
        val built = payment.notification(app)
            .setOngoing(true)
            .setAutoCancel(false)
            .setTicker(islandNote.sum)
            .setTimeoutAfter(60_000)
            .build()
        attachMaker(app, built, islandNote)
        post(app, id, built)
        main.postDelayed({
            if (posted(app, id) == null) {
                prefs(app).edit().putBoolean(KEY_REFUSED, true).apply()
                if (fallbackToOwn && canShowFallback(app, now())) show(app, now())
            }
        }, ANSWER_MS)
        fun release() {
            val note = posted(app, id) ?: return
            if (note.flags and Notification.FLAG_ONGOING_EVENT != 0) {
                // The maker asks not to repeat its island as a usual notification: the payment is in the app.
                if (VivoIsland.isHere) return notifications(app).cancel(id)
                post(app, id, now().notification(app).setOngoing(false).setAutoCancel(true).setSilent(true).build())
            }
        }
        main.postDelayed({ if (now().isAsked) main.postDelayed(::release, SYSTEM_MS) else release() }, SYSTEM_MS)
    }

    private fun attachHyperIslandExtras(notification: Notification, note: IslandNote, protocol: Int) {
        runCatching {
            val textInfo = JSONObject()
                .put("title", note.sum)
                .put("content", note.title)
            val paramIsland = JSONObject()
                .put("islandProperty", 1)
                .put("islandTime", 10)
                .put("smallIslandArea", JSONObject().put("textInfo", JSONObject().put("title", note.sum)))
                .put(
                    "bigIslandArea",
                    JSONObject()
                        .put("imageTextInfoLeft", JSONObject().put("type", 1).put("textInfo", textInfo))
                        .put("textInfo", JSONObject().put("title", note.detail))
                )
            val paramV2 = JSONObject()
                .put("protocol", protocol.coerceAtLeast(2))
                .put("enableFloat", true)
                .put("islandFirstFloat", true)
                .put("updatable", true)
                .put("ticker", note.sum)
                .put(
                    "baseInfo",
                    JSONObject()
                        .put("type", 1)
                        .put("title", note.sum)
                        .put("content", note.title)
                        .put("subContent", note.detail)
                )
                .put("param_island", paramIsland)
            notification.extras.putString("miui.focus.param", JSONObject().put("param_v2", paramV2).toString())
        }
    }

    /** What Android 16 asks of a notification for the island: ongoing, not auto-cancel, with a title and short text. */
    @RequiresApi(36)
    internal fun promoted(context: Context, plain: Notification, note: IslandNote): Notification {
        val live = Notification.Builder.recoverBuilder(context, plain.clone())
            .setOngoing(true)
            .setAutoCancel(false)
            .setCategory(Notification.CATEGORY_STATUS)
            .setShortCriticalText(note.sum)
            // If the app is closed before the time is up.
            .setTimeoutAfter(60_000)
            .addExtras(Bundle().apply { putBoolean("android.requestPromotedOngoing", true) })
        val quiet = live.build()
        if (quiet.hasPromotableCharacteristics()) return quiet
        // The first Android 16 took only coloured ones, the later take only those without a colour.
        return live.setColorized(true).setColor(color(context)).build()
    }

    // ---- The island of the app (created when the phone has no accessible Dynamic Island) ----

    private fun isScreenUnlocked(context: Context): Boolean =
        (context.getSystemService(Context.POWER_SERVICE) as PowerManager).isInteractive &&
            !(context.getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager).isKeyguardLocked

    /** On a locked or dark screen the notification tells it, in the app the app does. */
    private fun canShowNow(context: Context): Boolean =
        canDraw(context) && !MainActivity.isInFront && isScreenUnlocked(context)

    private fun show(app: Context, payment: PaymentNote): Boolean {
        val current = view
        if (current != null && current.isAttachedToWindow && !current.isUndone) {
            val updated = runCatching {
                shown = payment
                current.show(payment.forIsland(app))
                current.onMoved()
                current.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY)
                current.tell()
                turnToCard(current)
                true
            }.getOrDefault(false)
            if (updated) return true
        }
        view?.let { remove(it) }

        // Over the status bar with AccessibilityService; if unavailable or rejected by ROM, fall back to Application overlay.
        val candidates = buildList {
            val service = MBankScreenAccessibilityService.instance
            if (service != null) {
                add(service to WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY)
            }
            if (Settings.canDrawOverlays(app)) {
                val appOverlayType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
                } else {
                    @Suppress("DEPRECATION")
                    WindowManager.LayoutParams.TYPE_PHONE
                }
                add(windowContext(app, appOverlayType) to appOverlayType)
            }
        }

        for ((windowCtx, type) in candidates) {
            if (createOverlayWindow(app, windowCtx, type, payment)) return true
        }
        return false
    }

    private fun createOverlayWindow(
        app: Context,
        context: Context,
        type: Int,
        payment: PaymentNote
    ): Boolean = try {
        val manager = context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
        val inStatusBar = type == WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY || !isPushedDown
        val shape = shapeOf(context, manager, inStatusBar)
        val island = IslandView(
            context, shape, payment.forIsland(app), color(app),
            onOpen = {
                hide()
                app.startActivity(
                    Intent(app, MainActivity::class.java)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                )
            },
            onUndo = { ids ->
                PhraseRecorder.undo(app, ids)
                shown?.let { notifications(app).cancel(it.id) }
                view?.showUndone(app.tr("Отменено"))
                rest(leave, 1_400)
            },
            onChoose = { shown?.choose(app, it) },
            onSettle = { offer -> if (offer == null) shown?.takeBack(app) else shown?.settle(app, offer) }
        )
        island.onSwiped = ::hide
        island.onRotated = { remove(island) }
        island.onTurned = { turnToCard(island) }
        // While it is being read or scrolled it stays.
        island.onTouched = { if (island.size == IslandView.Size.CARD && !island.isUndone) rest(shrink, cardTime(island.context)) }
        val params = params(type, island, context)
        island.onMoved = {
            params.width = island.windowWidth
            params.height = island.windowHeight
            params.y = island.windowTop
            if (island.isAttachedToWindow) {
                runCatching { manager.updateViewLayout(island, params) }
            }
        }
        params.width = shape.cardWidth
        params.height = island.windowHeight
        manager.addView(island, params)
        windows = manager
        view = island
        shown = payment
        listenToMusic(app)
        island.post {
            if (inStatusBar && type != WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY) {
                val place = IntArray(2)
                island.getLocationOnScreen(place)
                // Some phones keep windows of apps under the status bar: there is no camera to go around.
                if (place[1] - params.y > 8 * app.resources.displayMetrics.density) {
                    isPushedDown = true
                    remove(island)
                    createOverlayWindow(app, context, type, payment)
                    return@post
                }
            }
            island.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY)
            island.tell()
            turnToCard(island)
        }
        true
    } catch (e: Exception) {
        Log.e(TAG, "The island was not shown with type $type: ${e.message}")
        false
    }

    @SuppressLint("RtlHardcoded")
    private fun params(type: Int, island: IslandView, context: Context): WindowManager.LayoutParams {
        val params = WindowManager.LayoutParams(
            island.windowWidth, island.windowHeight, type,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS or
                WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED,
            PixelFormat.TRANSLUCENT
        )
        params.gravity = Gravity.TOP or Gravity.CENTER_HORIZONTAL
        params.y = island.windowTop
        params.x = (island.shape.centerX - screenWidth(context) / 2f).toInt()
        params.title = "ARC Island"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            params.fitInsetsTypes = 0
            params.layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            params.layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
        }
        return params
    }

    private fun display(context: Context): Display =
        (context.getSystemService(Context.DISPLAY_SERVICE) as DisplayManager).getDisplay(Display.DEFAULT_DISPLAY)

    /** Android 11 and newer want a context made for the kind of the window. */
    private fun windowContext(app: Context, type: Int): Context =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            runCatching {
                app.createDisplayContext(display(app)).createWindowContext(type, null)
            }.getOrDefault(app)
        } else app

    private fun screenWidth(context: Context): Int {
        val size = android.graphics.Point()
        @Suppress("DEPRECATION")
        display(context).getRealSize(size)
        return size.x
    }

    /** The phone moves windows over other apps below the status bar. */
    private var isPushedDown = false

    @SuppressLint("DiscouragedApi", "InternalInsetResource")
    private fun statusBar(context: Context): Int {
        val bar = context.resources.getIdentifier("status_bar_height", "dimen", "android")
        return if (bar == 0) 0 else context.resources.getDimensionPixelSize(bar)
    }

    private fun number(context: Context, key: String) = (prefs(context).all[key] as? Number)?.toInt() ?: 0

    private fun reasonOf(context: Context, hole: CameraHole?): String? =
        PhoneIsland.reason(context, screenWidth(context), statusBar(context), hole?.width ?: 0)

    /** The phone's own island has come up while ours is shown: ours goes under it and stays there. */
    private fun makeRoom(island: IslandView) {
        if (island.shape.isUnder || isPushedDown || island !== view) return
        val shape = shapeOf(island.context, windows ?: return, true)
        if (shape.isUnder) island.moveTo(shape)
    }

    private var music: AudioManager.AudioPlaybackCallback? = null

    private fun listenToMusic(app: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O || music != null) return
        val listener = object : AudioManager.AudioPlaybackCallback() {
            override fun onPlaybackConfigChanged(configs: MutableList<AudioPlaybackConfiguration>?) {
                if (PhoneIsland.isPlaying(configs)) view?.let(::makeRoom)
            }
        }
        music = listener
        app.getSystemService(AudioManager::class.java).registerAudioPlaybackCallback(listener, main)
    }

    private fun stopListening(context: Context) {
        val listener = music ?: return
        music = null
        context.getSystemService(AudioManager::class.java).unregisterAudioPlaybackCallback(listener)
    }

    private fun shapeOf(context: Context, manager: WindowManager, inStatusBar: Boolean): IslandShape {
        val density = context.resources.displayMetrics.density
        val hole = holeOf(cutoutOf(context, manager), statusBar(context))
        val isTaken = inStatusBar && reasonOf(context, hole) != null
        return IslandShape.of(
            screenWidth = screenWidth(context),
            statusBar = statusBar(context),
            hole = hole,
            density = density,
            inStatusBar = inStatusBar,
            size = (number(context, KEY_HOLE) * density).toInt(),
            shift = (number(context, KEY_SHIFT) * density).toInt(),
            taken = if (isTaken) PhoneIsland.edge(screenWidth(context), statusBar(context), hole, density) else 0
        )
    }

    private fun cutoutOf(context: Context, manager: WindowManager): DisplayCutout? = when {
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.R ->
            runCatching { manager.maximumWindowMetrics.windowInsets.displayCutout }.getOrNull()
                ?: display(context).cutout
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q -> display(context).cutout
        else -> null
    }

    private fun holeOf(cutout: DisplayCutout?, statusBar: Int): CameraHole? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q || cutout == null) return null
        val box = cutout.boundingRectTop.takeIf { !it.isEmpty }
            ?: cutout.boundingRects.firstOrNull { !it.isEmpty && it.top <= statusBar.coerceAtLeast(1) / 2 }
            ?: return null
        // The box is what the apps should keep away from, often much bigger than the lens. The outline is the lens.
        lensOf(cutout)?.let { if (box.contains(it) && it.width() < box.width()) box.set(it) }
        return CameraHole(box.left, box.top, box.right, box.bottom)
    }

    private fun lensOf(cutout: DisplayCutout): Rect? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return null
        val outline = cutout.cutoutPath ?: return null
        val bounds = RectF()
        @Suppress("DEPRECATION")
        outline.computeBounds(bounds, true)
        return Rect().also { bounds.roundOut(it) }.takeIf { !it.isEmpty }
    }

    /** What the phone says about its camera and its island, to be sent to the makers of the app. Nothing private. */
    fun report(context: Context): String {
        val app = context.applicationContext
        val manager = context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
        val cutout = runCatching { cutoutOf(context, manager) }.getOrNull()
        val hole = holeOf(cutout, statusBar(context))
        val system = listOf("ro.vivo.os.build.display.id", "ro.mi.os.version.name", "ro.build.version.oneui")
            .map(::systemProperty).filter { it.isNotEmpty() }
        return buildList {
            add("${Build.MANUFACTURER} ${Build.MODEL}, Android ${Build.VERSION.RELEASE}, ${system.joinToString().ifEmpty { Build.DISPLAY }}")
            add("screen ${screenWidth(context)}, density ${context.resources.displayMetrics.density}, status bar ${statusBar(context)}")
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) add("cutout ${cutout?.boundingRects}, lens ${cutout?.let(::lensOf)}, used $hole")
            add("set by hand ${number(app, KEY_HOLE)} ${number(app, KEY_SHIFT)}, pushed down $isPushedDown")
            add("camera taken by ${reasonOf(context, hole)}, windows ${PhoneIsland.systemWindows().map { it.toShortString() }}")
            add("service ${MBankScreenAccessibilityService.instance != null}, overlay ${Settings.canDrawOverlays(app)}")
            add("live ${isAndroidLiveOpen(app)}, hyper ${hyperFocusProtocol(app)}, vivo ${VivoIsland.isHere}")
            add("seen ${seen(app)}, refused ${prefs(app).getBoolean(KEY_REFUSED, false)}, phone ${isPhoneUsed(app)}")
        }.joinToString("\n")
    }

    private fun turnToCard(island: IslandView) {
        makeRoom(island)
        island.turnTo(IslandView.Size.CARD)
        rest(shrink, cardTime(island.context))
    }

    private fun turnToStrip(island: IslandView) {
        makeRoom(island)
        // There is one island: having told its news, ours leaves the place to the phone's. A question waits.
        if (island.shape.isUnder && shown?.isAsked != true) return hide()
        island.turnTo(IslandView.Size.SMALL)
        rest(leave, if (shown?.isAsked == true) QUESTION_STRIP_MS else STRIP_MS)
    }

    /** Longer for those who asked the phone for more time to read. */
    private fun cardTime(context: Context): Long {
        val time = when {
            view?.isChoosing == true -> QUESTION_MS
            shown?.isAnswered == true -> CHOSEN_MS
            else -> CARD_MS
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return time.toLong()
        val manager = context.getSystemService(Context.ACCESSIBILITY_SERVICE) as AccessibilityManager
        return manager.getRecommendedTimeoutMillis(
            time, AccessibilityManager.FLAG_CONTENT_TEXT or AccessibilityManager.FLAG_CONTENT_CONTROLS
        ).toLong()
    }

    private fun rest(next: Runnable, delay: Long) {
        main.removeCallbacks(shrink)
        main.removeCallbacks(leave)
        main.postDelayed(next, delay)
    }

    /** Back into the camera. */
    fun hide() {
        val island = view ?: return
        main.removeCallbacks(shrink)
        main.removeCallbacks(leave)
        island.turnTo(IslandView.Size.HIDDEN) { remove(island) }
    }

    private fun remove(island: IslandView) {
        island.stop()
        try {
            windows?.removeViewImmediate(island)
        } catch (_: Exception) {}
        if (view === island) {
            main.removeCallbacks(shrink)
            main.removeCallbacks(leave)
            stopListening(island.context)
            view = null
            windows = null
            shown = null
        }
    }
}
