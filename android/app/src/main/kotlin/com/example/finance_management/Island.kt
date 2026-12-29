package com.example.finance_management

import android.annotation.SuppressLint
import android.app.KeyguardManager
import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.util.Log
import android.view.Display
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.WindowManager
import android.view.accessibility.AccessibilityManager
import androidx.annotation.RequiresApi
import org.json.JSONObject

/**
 * Tells about a recorded payment at the camera. When the phone has an island of
 * its own and lets other apps in (live notifications of Android 16), the payment
 * goes there. Otherwise the app draws its own island, if it may draw over others.
 *
 * Android may say that the app is let in while the maker of the phone draws only
 * the apps of its own list and shows nothing. The app cannot see that, so the
 * island of the phone is used once the person has seen a sum in it.
 */
object Island {
    private const val TAG = "Island"
    private const val KEY_ON = "flutter.arc_island"
    /** What the person said after the check: whether the sum was in the island of the phone. */
    private const val KEY_SEEN = "flutter.arc_island_seen"
    /** Set when the phone promised its island and did not give it. */
    private const val KEY_REFUSED = "arc_island_refused"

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

    private fun isPhoneIslandOpen(context: Context): Boolean =
        Build.VERSION.SDK_INT >= 36 && notifications(context).canPostPromotedNotifications()

    private fun canDraw(context: Context) =
        MBankScreenAccessibilityService.instance != null || Settings.canDrawOverlays(context)

    /** For the settings: whose island is used and what is missing. */
    fun status(context: Context): Map<String, Any> = mapOf(
        "phone" to isPhoneUsed(context),
        "open" to isPhoneIslandOpen(context),
        "refused" to prefs(context).getBoolean(KEY_REFUSED, false),
        "canDraw" to canDraw(context),
        "settings" to (phoneSettings(context) != null)
    )

    /** The page where live notifications of the app are allowed, if the phone has one. */
    private fun phoneSettings(context: Context): Intent? {
        if (Build.VERSION.SDK_INT < 36) return null
        return Intent(Settings.ACTION_APP_NOTIFICATION_PROMOTION_SETTINGS)
            .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            .takeIf { it.resolveActivity(context.packageManager) != null }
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
        if (isPhoneUsed(context)) seen(context) == true || isGoogle else canShowNow(context)

    private val isGoogle get() = Build.MANUFACTURER.equals("Google", ignoreCase = true)

    private fun isPhoneUsed(context: Context) = isPhoneIslandChosen(
        isOpen = isPhoneIslandOpen(context) && !prefs(context).getBoolean(KEY_REFUSED, false),
        seen = seen(context),
        isGoogle = isGoogle,
        canDraw = canDraw(context)
    )

    /** Tells about [payment]; the island takes over the sound and the banner of its notification. */
    fun tell(context: Context, payment: PaymentNote) = main.post {
        val app = context.applicationContext
        latest = payment
        if (!isOn(app)) return@post post(app, payment.id, payment.notification(app).build())
        if (Build.VERSION.SDK_INT >= 36 && isPhoneUsed(app)) return@post tellThroughPhone(app, payment)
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
            val isInPhone = Build.VERSION.SDK_INT >= 36 && now.flags and Notification.FLAG_ONGOING_EVENT != 0
            post(app, payment.id, if (isInPhone) promoted(app, plain, payment.forIsland(app)) else plain)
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

    /** From the settings: the island as it will be, nothing is recorded. */
    fun tryOut(context: Context): Boolean {
        val app = context.applicationContext
        if (isPhoneUsed(app)) return checkPhone(app)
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
        understand(app, sample, 500, null) { if (isPhone) checkPhone(app, it) else show(app, it) }
        return true
    }

    /** Sends a sample to the island of the phone a little later, so that the app can be left first. */
    fun checkPhone(context: Context, payment: PaymentNote = sample(context.applicationContext)): Boolean {
        val app = context.applicationContext
        if (Build.VERSION.SDK_INT < 36 || !isPhoneIslandOpen(app)) return false
        // The phone may have changed its mind since the last time.
        prefs(app).edit().putBoolean(KEY_REFUSED, false).apply()
        main.postDelayed({
            latest = payment
            tellThroughPhone(app, payment)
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

    // ---- The island of the phone ----

    private fun posted(context: Context, id: Int) =
        notifications(context).activeNotifications.firstOrNull { it.id == id }?.notification

    @RequiresApi(36)
    private fun tellThroughPhone(app: Context, payment: PaymentNote) {
        val id = payment.id
        /** Its category may have been added meanwhile. */
        fun now() = latest?.takeIf { it.id == id } ?: payment
        post(app, id, promoted(app, payment.notification(app).build(), payment.forIsland(app)))
        main.postDelayed({
            val note = posted(app, id) ?: return@postDelayed
            val isTaken = note.flags and Notification.FLAG_PROMOTED_ONGOING != 0
            prefs(app).edit().putBoolean(KEY_REFUSED, !isTaken).apply()
            if (!isTaken) {
                // It must not stay as a notification that cannot be swiped away.
                post(app, id, now().notification(app).setSilent(true).build())
                if (!payment.isSample && canShowNow(app)) show(app, now())
            }
        }, ANSWER_MS)
        fun release() {
            // Undone or swiped away meanwhile: do not bring it back.
            val note = posted(app, id) ?: return
            if (note.flags and Notification.FLAG_ONGOING_EVENT != 0) {
                post(app, id, now().notification(app).setSilent(true).build())
            }
        }
        main.postDelayed({ if (now().isAsked) main.postDelayed(::release, SYSTEM_MS) else release() }, SYSTEM_MS)
    }

    /** What Android 16 asks of a notification for the island: ongoing, with a title and a short text. */
    @RequiresApi(36)
    internal fun promoted(context: Context, plain: Notification, note: IslandNote): Notification {
        val live = Notification.Builder.recoverBuilder(context, plain.clone())
            .setOngoing(true)
            .setShortCriticalText(note.sum)
            // If the app is closed before the time is up.
            .setTimeoutAfter(60_000)
            .addExtras(Bundle().apply { putBoolean("android.requestPromotedOngoing", true) })
        val quiet = live.build()
        if (quiet.hasPromotableCharacteristics()) return quiet
        // The first Android 16 took only coloured ones, the later take only those without a colour.
        return live.setColorized(true).setColor(color(context)).build()
    }

    // ---- The island of the app ----

    /** On a locked or dark screen the notification tells it, in the app the app does. */
    private fun canShowNow(context: Context): Boolean =
        canDraw(context) && !MainActivity.isInFront &&
            (context.getSystemService(Context.POWER_SERVICE) as PowerManager).isInteractive &&
            !(context.getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager).isKeyguardLocked

    private fun show(app: Context, payment: PaymentNote): Boolean = try {
        view?.let { remove(it) }
        // Over the status bar only with the reading of the screen, otherwise right under its icons.
        val service = MBankScreenAccessibilityService.instance
        val type = when {
            service != null -> WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.O -> WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            else -> @Suppress("DEPRECATION") WindowManager.LayoutParams.TYPE_PHONE
        }
        val context = service ?: windowContext(app, type)
        val manager = context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
        val shape = shapeOf(context, manager)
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
                notifications(app).cancel(payment.id)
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
            if (island.isAttachedToWindow) manager.updateViewLayout(island, params)
        }
        params.width = shape.cardWidth
        params.height = island.windowHeight
        manager.addView(island, params)
        windows = manager
        view = island
        shown = payment
        island.post {
            island.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY)
            island.tell()
            turnToCard(island)
        }
        true
    } catch (e: Exception) {
        Log.e(TAG, "The island was not shown: ${e.message}")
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
            app.createDisplayContext(display(app)).createWindowContext(type, null)
        } else app

    private fun screenWidth(context: Context): Int {
        val size = android.graphics.Point()
        @Suppress("DEPRECATION")
        display(context).getRealSize(size)
        return size.x
    }

    @SuppressLint("DiscouragedApi", "InternalInsetResource")
    private fun shapeOf(context: Context, manager: WindowManager): IslandShape {
        val cutout = when {
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.R -> manager.maximumWindowMetrics.windowInsets.displayCutout
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q -> display(context).cutout
            else -> null
        }
        val hole = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            cutout?.boundingRectTop?.takeIf { !it.isEmpty }?.let { CameraHole(it.left, it.top, it.right, it.bottom) }
        } else null
        val bar = context.resources.getIdentifier("status_bar_height", "dimen", "android")
        return IslandShape.of(
            screenWidth = screenWidth(context),
            statusBar = if (bar == 0) 0 else context.resources.getDimensionPixelSize(bar),
            hole = hole,
            density = context.resources.displayMetrics.density
        )
    }

    private fun turnToCard(island: IslandView) {
        island.turnTo(IslandView.Size.CARD)
        rest(shrink, cardTime(island.context))
    }

    private fun turnToStrip(island: IslandView) {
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
            view = null
            windows = null
            shown = null
        }
    }
}
