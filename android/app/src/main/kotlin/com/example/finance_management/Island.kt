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
import androidx.core.app.NotificationCompat

/**
 * Tells about a recorded payment at the camera. When the phone has an island of
 * its own and lets other apps in (live notifications of Android 16), the payment
 * goes there. Otherwise the app draws its own island, if it may draw over others.
 */
object Island {
    private const val TAG = "Island"
    private const val KEY_ON = "flutter.arc_island"
    private const val KEY_OWN = "flutter.arc_island_own"
    /** Set when the phone promised its island and did not give it. */
    private const val KEY_REFUSED = "arc_island_refused"

    private const val CARD_MS = 5_000
    private const val STRIP_MS = 6_000L
    private const val SYSTEM_MS = 12_000L
    /** So long the phone thinks whether to take the notification into its island. */
    private const val ANSWER_MS = 400L

    private val main = Handler(Looper.getMainLooper())
    private var view: IslandView? = null
    private var windows: WindowManager? = null
    private val shrink = Runnable { view?.let { turnToStrip(it) } }
    private val leave = Runnable { hide() }

    private fun prefs(context: Context) =
        context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

    fun isOn(context: Context) = prefs(context).all[KEY_ON] != false

    /** The colour chosen in the app. */
    private fun color(context: Context) =
        (prefs(context).all["flutter.arc_island_color"] as? Number)?.toInt() ?: IslandView.HONEY

    private fun isOwnChosen(context: Context) = prefs(context).all[KEY_OWN] == true

    private fun notifications(context: Context) =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    private fun isPhoneIslandOpen(context: Context): Boolean =
        Build.VERSION.SDK_INT >= 36 && notifications(context).canPostPromotedNotifications()

    private fun canDraw(context: Context) =
        MBankScreenAccessibilityService.instance != null || Settings.canDrawOverlays(context)

    /** For the settings: whose island is used and what is missing. */
    fun status(context: Context): Map<String, Any> = mapOf(
        "phone" to (isPhoneIslandOpen(context) && !prefs(context).getBoolean(KEY_REFUSED, false)),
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
    fun willTell(context: Context) = isOn(context) && (isPhoneUsed(context) || canShowNow(context))

    private fun isPhoneUsed(context: Context) =
        !isOwnChosen(context) && isPhoneIslandOpen(context) && !prefs(context).getBoolean(KEY_REFUSED, false)

    /** Posts [notification]; the island takes over its sound and its banner. */
    fun tell(context: Context, id: Int, notification: NotificationCompat.Builder, note: IslandNote) = main.post {
        val app = context.applicationContext
        if (!isOn(app)) return@post post(app, id, notification.build())
        if (Build.VERSION.SDK_INT >= 36 && isPhoneUsed(app)) {
            return@post tellThroughPhone(app, id, notification, note)
        }
        val isShown = canShowNow(app) && show(app, note, id)
        post(app, id, notification.setSilent(isShown).build())
    }

    /** From the settings: the island as it will be, nothing is recorded. */
    fun tryOut(context: Context): Boolean {
        // Asks the phone anew even if it refused before: it may be allowed since.
        val app = context.applicationContext
        val note = IslandNote("−120 сом", app.tr("Кофе"), app.tr("Пример, ничего не записано"))
        if (Build.VERSION.SDK_INT >= 36 && !isOwnChosen(app) && isPhoneIslandOpen(app)) {
            val sample = NotificationCompat.Builder(app, TransactionDeduplicationManager.channel(app))
                .setSmallIcon(R.drawable.ic_stat_capybara)
                .setContentTitle(note.sum)
                .setContentText("${note.title}. ${note.detail}")
                .setTimeoutAfter(SYSTEM_MS)
                .setAutoCancel(true)
            tellThroughPhone(app, SAMPLE_ID, sample, note)
            return true
        }
        return canDraw(app) && show(app, note, SAMPLE_ID)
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

    @RequiresApi(36)
    private fun tellThroughPhone(app: Context, id: Int, notification: NotificationCompat.Builder, note: IslandNote) {
        val plain = notification.build()
        post(app, id, promoted(app, plain, note))
        fun posted() = notifications(app).activeNotifications.firstOrNull { it.id == id }?.notification
        main.postDelayed({
            val now = posted() ?: return@postDelayed
            val isTaken = now.flags and Notification.FLAG_PROMOTED_ONGOING != 0
            prefs(app).edit().putBoolean(KEY_REFUSED, !isTaken).apply()
            if (!isTaken) {
                // It must not stay as a notification that cannot be swiped away.
                post(app, id, notification.setSilent(true).build())
                if (canShowNow(app) || (id == SAMPLE_ID && canDraw(app))) show(app, note, id)
            }
        }, ANSWER_MS)
        main.postDelayed({
            // Undone or swiped away meanwhile: do not bring it back.
            val now = posted() ?: return@postDelayed
            if (now.flags and Notification.FLAG_ONGOING_EVENT != 0) post(app, id, notification.setSilent(true).build())
        }, SYSTEM_MS)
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

    private fun show(app: Context, note: IslandNote, id: Int): Boolean = try {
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
            context, shape, note, color(app),
            onOpen = {
                hide()
                app.startActivity(
                    Intent(app, MainActivity::class.java)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                )
            },
            onUndo = { ids ->
                PhraseRecorder.undo(app, ids)
                notifications(app).cancel(id)
                view?.showUndone(app.tr("Отменено"))
                rest(leave, 1_400)
            }
        )
        island.onSwiped = ::hide
        island.onRotated = { remove(island) }
        island.onTurned = { turnToCard(island) }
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
        rest(leave, STRIP_MS)
    }

    /** Longer for those who asked the phone for more time to read. */
    private fun cardTime(context: Context): Long {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return CARD_MS.toLong()
        val manager = context.getSystemService(Context.ACCESSIBILITY_SERVICE) as AccessibilityManager
        return manager.getRecommendedTimeoutMillis(
            CARD_MS, AccessibilityManager.FLAG_CONTENT_TEXT or AccessibilityManager.FLAG_CONTENT_CONTROLS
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
        }
    }
}
