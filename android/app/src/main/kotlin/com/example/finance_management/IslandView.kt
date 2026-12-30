package com.example.finance_management

import android.animation.Animator
import android.animation.AnimatorListenerAdapter
import android.animation.ValueAnimator
import android.annotation.SuppressLint
import android.content.Context
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.Outline
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.text.TextUtils
import android.util.TypedValue
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.MotionEvent
import android.view.View
import android.view.ViewOutlineProvider
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView

/** What the island says. */
data class IslandNote(
    val sum: String,
    val title: String,
    val detail: String,
    /** The records to take back; without them there is nothing to undo. */
    val undoIds: List<String> = emptyList(),
    val category: Choice? = null,
    val choices: List<Choice> = emptyList(),
    /** The category is asked for. */
    val isAsked: Boolean = false,
    val debt: Offer? = null,
    val splits: List<Offer> = emptyList(),
    /** What was written into the debts. */
    val settled: Offer? = null
)

/**
 * The black island around the camera. It grows out of the camera into a card,
 * then rests as a strip with the sum. The card is laid out once, only its
 * outline moves, so the animation costs no layout. When the app could not tell
 * the category, the card asks and offers the likely ones.
 */
@SuppressLint("ViewConstructor")
class IslandView(
    context: Context,
    shape: IslandShape,
    note: IslandNote,
    private val color: Int,
    private val onOpen: () -> Unit,
    private val onUndo: (List<String>) -> Unit,
    private val onChoose: (Choice) -> Unit = {},
    /** Null takes the debt back. */
    private val onSettle: (Offer?) -> Unit = {}
) : FrameLayout(context) {

    enum class Size { HIDDEN, SMALL, CARD }

    var shape = shape
        private set

    private val density = resources.displayMetrics.density
    private fun dp(value: Int) = (value * density).toInt()

    private val body = FrameLayout(context)
    private val card = LinearLayout(context)
    private val strip = FrameLayout(context)
    private val sumText = text(21f, 700, Color.WHITE)
    private val titleText = text(15f, 600, Color.WHITE)
    private val detailText = text(13f, 400, GREY).apply { maxLines = 2 }
    private val undo = text(14f, 600, INK)
    private val picture = ImageView(context)
    private val coin = View(context)
    private val stripSum = text(14f, 700, Color.WHITE)
    private val stripPicture = ImageView(context)
    private val stripMark = text(17f, 800, color)
    private val ornament = ImageView(context)
    private val categories = CategoryPicker(
        context, color, ::text,
        onChoose = {
            confirm()
            onChoose(it)
        },
        onSettle = {
            if (it != null) confirm()
            onSettle(it)
        },
        onResized = {
            fit()
            // There is more to read now.
            onTouched()
        }
    )

    private var animator: ValueAnimator? = null
    private var level = 0f
    private var downX = 0f
    private var downY = 0f
    private var smallWidth = 0
    private var cardHeight = 0
    /** On its way to [cardHeight]. */
    private var drawnHeight = 0f
    private var stretching: ValueAnimator? = null
    private var isDrawingLine = false
    private var isSwiping = false
    private var isIncome = false

    /** Room under the card for the spring. */
    private val slack = dp(12)

    var isUndone = false
        private set

    /** The person is choosing: the card must not go away. */
    val isChoosing get() = categories.isOffering

    private fun confirm() {
        performHapticFeedback(
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) HapticFeedbackConstants.CONFIRM
            else HapticFeedbackConstants.VIRTUAL_KEY
        )
        isDrawingLine = true
    }

    var size = Size.HIDDEN
        private set

    /** The window has to be as big as this, and no bigger: it takes the touches. */
    val windowWidth get() = if (size == Size.CARD) shape.cardWidth else smallWidth + dp(8)
    val windowHeight get() = lead + if (size == Size.CARD) maxOf(cardHeight, drawnHeight.toInt()) + slack else shape.smallHeight

    /** Where the window begins: under the island of the phone it must not take its touches. */
    val windowTop get() = shape.top - lead
    private val lead get() = if (shape.isUnder) minOf(dp(6), shape.top) else shape.top

    var onMoved: () -> Unit = {}
    var onTurned: () -> Unit = {}
    var onTouched: () -> Unit = {}

    init {
        clipChildren = false
        body.setBackgroundColor(Color.BLACK)
        body.clipToOutline = true
        body.outlineProvider = object : ViewOutlineProvider() {
            override fun getOutline(view: View, outline: Outline) {
                val (width, height, radius) = extent()
                val left = ((shape.cardWidth - width) / 2).toInt()
                outline.setRoundRect(left, 0, shape.cardWidth - left, height.toInt(), radius)
            }
        }
        buildCard()
        buildStrip()
        show(note)
        listen()
    }

    private fun buildCard() {
        card.orientation = LinearLayout.VERTICAL
        card.setPadding(dp(16), shape.cardPadding, dp(16), dp(12))
        val row = LinearLayout(context).apply { gravity = Gravity.CENTER_VERTICAL }
        picture.apply {
            setImageResource(R.drawable.ic_stat_capybara)
            setColorFilter(INK)
            background = GradientDrawable().apply { shape = GradientDrawable.OVAL; setColor(this@IslandView.color) }
            setPadding(dp(8), dp(8), dp(8), dp(8))
        }
        row.addView(picture, LinearLayout.LayoutParams(dp(44), dp(44)))
        val words = LinearLayout(context).apply { orientation = LinearLayout.VERTICAL }
        words.addView(sumText, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))
        words.addView(titleText)
        words.addView(detailText)
        row.addView(words, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f).apply {
            marginStart = dp(12)
            marginEnd = dp(8)
        })
        undo.apply {
            text = context.tr("Отменить")
            gravity = Gravity.CENTER
            minHeight = dp(44)
            stateListAnimator = IslandMotion.press()
            setPadding(dp(14), 0, dp(14), 0)
        }
        row.addView(undo)
        card.addView(row)
        card.addView(
            categories,
            LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT)
                .apply { topMargin = dp(12) }
        )
        ornament.apply {
            setImageResource(R.drawable.widget_ornament)
            setColorFilter(this@IslandView.color)
            scaleType = ImageView.ScaleType.CENTER_CROP
            importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
        }
        card.addView(
            ornament,
            LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(16)).apply { topMargin = dp(10) }
        )
        card.pivotX = shape.cardWidth / 2f
        card.pivotY = 0f
        body.addView(card, LayoutParams(shape.cardWidth, LayoutParams.WRAP_CONTENT))
        coin.background = GradientDrawable().apply {
            shape = GradientDrawable.OVAL
            setColor(this@IslandView.color)
            setStroke(dp(2), INK)
        }
        coin.visibility = GONE
        coin.importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
        body.addView(coin, LayoutParams(dp(16), dp(16)))
    }

    private fun buildStrip() {
        stripPicture.setImageResource(R.drawable.ic_stat_capybara)
        stripPicture.setColorFilter(color)
        stripMark.text = "?"
        stripMark.gravity = Gravity.CENTER
        for (sign in listOf(stripPicture, stripMark)) {
            strip.addView(sign, LayoutParams(dp(20), dp(20), Gravity.CENTER_VERTICAL or Gravity.LEFT).apply {
                leftMargin = dp(12)
            })
        }
        strip.addView(
            stripSum,
            LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT, Gravity.CENTER_VERTICAL or Gravity.RIGHT)
                .apply { rightMargin = dp(12) }
        )
        body.addView(strip)
    }

    /** New words on the same island. */
    fun show(note: IslandNote) {
        sumText.text = note.sum
        isIncome = note.sum.startsWith("+")
        sumText.paintFlags = sumText.paintFlags and Paint.STRIKE_THRU_TEXT_FLAG.inv()
        titleText.text = note.title
        detailText.text = note.detail
        undo.visibility = if (note.undoIds.isEmpty()) GONE else VISIBLE
        undo.setOnClickListener { onUndo(note.undoIds) }
        // Beside the categories it steps back.
        val isQuiet = note.isAsked || note.category != null || note.settled != null
        undo.setTextColor(if (isQuiet) color else INK)
        undo.background = GradientDrawable().apply {
            cornerRadius = dp(14).toFloat()
            setColor(if (isQuiet) CategoryPicker.GROUND else this@IslandView.color)
        }
        body.contentDescription = listOf(note.sum, note.title, note.detail).joinToString(", ")
        categories.show(note)
        stripMark.visibility = if (note.isAsked) VISIBLE else GONE
        stripPicture.visibility = if (note.isAsked) GONE else VISIBLE

        this.note = note
        buildSides(note)

        sumText.textSize = 21f
        measureCard()
        // The sum is shown whole.
        while (sumText.paint.measureText(note.sum) > sumText.measuredWidth && sumText.textSize > 11 * density) {
            sumText.setTextSize(TypedValue.COMPLEX_UNIT_PX, sumText.textSize - density)
            measureCard()
        }
        fit()
    }

    private lateinit var note: IslandNote

    /** Goes under the island of the phone, which has come up meanwhile. */
    fun moveTo(place: IslandShape) {
        shape = place
        card.setPadding(dp(16), place.cardPadding, dp(16), dp(12))
        buildSides(note)
        measureCard()
        cardHeight = card.measuredHeight
        stretching?.removeAllListeners()
        stretching?.cancel()
        categories.alpha = 1f
        categories.translationY = 0f
        drawnHeight = cardHeight.toFloat()
        place()
        onMoved()
        if (!canMove()) return
        alpha = 0f
        animate().alpha(1f).setDuration(220).start()
    }

    private fun buildSides(note: IslandNote) {
        // A long sum goes without the name of the money, then in smaller letters: it is never rounded.
        val room = shape.widestSide - dp(20)
        stripSum.textSize = 14f
        stripSum.text = note.sum
        if (stripWidth() > room) stripSum.text = note.sum.removeSuffix("сом").trim()
        while (stripWidth() > room && stripSum.textSize > 9 * density) {
            stripSum.setTextSize(TypedValue.COMPLEX_UNIT_PX, stripSum.textSize - density / 2)
        }
        smallWidth = shape.smallWidth(maxOf(stripWidth() + dp(20), dp(44)))
        strip.layoutParams = LayoutParams(smallWidth, shape.smallHeight, Gravity.TOP or Gravity.CENTER_HORIZONTAL)
    }

    /** The card takes as much room as its words and buttons need. */
    private fun fit() {
        measureCard()
        cardHeight = card.measuredHeight
        stretching?.removeAllListeners()
        stretching?.cancel()
        val from = drawnHeight
        val isStretched = size == Size.CARD && level > 1.9f && from > 0 && from.toInt() != cardHeight && canMove()
        if (!isStretched) {
            drawnHeight = cardHeight.toFloat()
            place()
            return drawLine()
        }
        place()
        if (categories.isOffering && !isDrawingLine) IslandMotion.wonder(picture)
        categories.alpha = 0f
        stretching = ValueAnimator.ofFloat(0f, 1f).apply {
            duration = 480
            interpolator = IslandMotion.spring
            addUpdateListener {
                val part = it.animatedValue as Float
                drawnHeight = from + (cardHeight - from) * part
                categories.alpha = (part * 1.5f - 0.5f).coerceIn(0f, 1f)
                categories.translationY = -dp(8) * (1 - part)
                body.invalidateOutline()
            }
            addListener(object : AnimatorListenerAdapter() {
                override fun onAnimationEnd(animation: Animator) = place()
            })
            start()
        }
        drawLine()
    }

    /** The window and the black ground hold the higher of the two cards until the smaller one is reached. */
    private fun place() {
        val place = LayoutParams(
            shape.cardWidth, maxOf(cardHeight, drawnHeight.toInt()) + slack, Gravity.TOP or Gravity.CENTER_HORIZONTAL
        )
        place.topMargin = lead
        if (body.parent == null) addView(body, place) else body.layoutParams = place
        apply(level)
        if (size == Size.CARD) onMoved()
    }

    /** The ornament is drawn anew: the answer has been taken. */
    private fun drawLine() {
        if (!isDrawingLine) return
        isDrawingLine = false
        if (!canMove()) return
        IslandMotion.hop(picture, dp(7).toFloat())
        ValueAnimator.ofFloat(0f, 1f).apply {
            duration = 600
            addUpdateListener { drawOrnament(it.animatedValue as Float) }
            start()
        }
    }

    private fun drawOrnament(part: Float) {
        ornament.clipBounds = Rect(0, 0, ((shape.cardWidth - dp(32)) * part).toInt(), dp(16))
    }

    private fun canMove() = Build.VERSION.SDK_INT < Build.VERSION_CODES.O || ValueAnimator.areAnimatorsEnabled()

    private fun measureCard() = card.measure(
        MeasureSpec.makeMeasureSpec(shape.cardWidth, MeasureSpec.EXACTLY),
        MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED)
    )

    private fun stripWidth() = Math.ceil(stripSum.paint.measureText(stripSum.text.toString()).toDouble()).toInt()

    fun showUndone(told: String) {
        sumText.paintFlags = sumText.paintFlags or Paint.STRIKE_THRU_TEXT_FLAG
        detailText.text = told
        undo.visibility = GONE
        isUndone = true
        body.contentDescription = told
        categories.visibility = GONE
        fit()
        if (canMove()) IslandMotion.shake(card, dp(6).toFloat())
    }

    /** Announces itself to those who cannot see it. */
    fun tell() {
        @Suppress("DEPRECATION")
        body.announceForAccessibility(body.contentDescription)
    }

    fun turnTo(target: Size, then: () -> Unit = {}) {
        animator?.removeAllListeners()
        animator?.cancel()
        val isGrowing = target > size
        val isFirst = size == Size.HIDDEN
        size = target
        // The window is widened before the island grows and narrowed after it has shrunk.
        if (isGrowing) onMoved()
        val end = target.ordinal.toFloat()
        fun finish() {
            apply(end)
            card.setLayerType(LAYER_TYPE_NONE, null)
            if (!isGrowing) onMoved()
            then()
        }
        if (!canMove()) return finish()
        animator = ValueAnimator.ofFloat(level, end).apply {
            duration = when {
                target == Size.HIDDEN -> 240
                isGrowing -> 620
                else -> 520
            }
            interpolator = if (target == Size.HIDDEN) IslandMotion.leaving else IslandMotion.spring
            addUpdateListener { apply(it.animatedValue as Float) }
            addListener(object : AnimatorListenerAdapter() {
                override fun onAnimationEnd(animation: Animator) = finish()
            })
            // The words are drawn once and then only moved.
            card.setLayerType(LAYER_TYPE_HARDWARE, null)
            start()
        }
        when {
            target == Size.SMALL && stripMark.visibility == VISIBLE -> IslandMotion.call(stripMark)
            target != Size.CARD || !isGrowing -> {}
            categories.isOffering -> IslandMotion.wonder(picture)
            isFirst -> tossCoin()
        }
    }

    private var tossing: ValueAnimator? = null

    /** Money that came falls out of the camera to the capybara, money that went flies away. */
    private fun tossCoin() {
        val radius = dp(8)
        val far = shape.cardWidth / 2f - radius
        val near = dp(16) + dp(22) - radius.toFloat()
        val high = shape.cardPadding / 2f - radius
        // From the top of its circle, so that it does not cross the sum.
        val low = shape.cardPadding - radius.toFloat()
        tossing = ValueAnimator.ofFloat(0f, 1f).apply {
            startDelay = 160
            duration = 520
            addUpdateListener {
                val part = it.animatedValue as Float
                // From the camera to the capybara, or the other way.
                val way = if (isIncome) part else 1 - part
                coin.visibility = if (part > 0f && part < 1f) VISIBLE else GONE
                coin.translationX = far + (near - far) * way
                coin.translationY = high + (low - high) * way * way
                coin.scaleX = Math.abs(Math.cos(part * Math.PI * 3)).toFloat().coerceAtLeast(0.15f)
                coin.alpha = (Math.min(part, 1 - part) * 8).coerceIn(0f, 1f)
            }
            addListener(object : AnimatorListenerAdapter() {
                override fun onAnimationEnd(animation: Animator) {
                    coin.visibility = GONE
                    if (isIncome) IslandMotion.hop(picture, dp(6).toFloat())
                }
            })
            start()
        }
        if (!isIncome) IslandMotion.hop(picture, dp(6).toFloat())
    }

    fun stop() {
        animator?.removeAllListeners()
        animator?.cancel()
        stretching?.removeAllListeners()
        stretching?.cancel()
        tossing?.removeAllListeners()
        tossing?.cancel()
    }

    /** 0 is the camera itself, 1 the strip, 2 the card. */
    internal fun apply(value: Float) {
        level = value
        val open = ((value - 1.3f) / 0.7f).coerceIn(0f, 1f)
        card.alpha = open
        // The card comes out of the camera, it does not just appear.
        card.scaleX = 0.88f + 0.12f * open
        card.scaleY = card.scaleX
        card.translationY = -dp(18) * (1 - open)
        strip.alpha = if (size == Size.CARD) 0f else (1 - Math.abs(value - 1) * 2.5f).coerceIn(0f, 1f)
        // The picture and the sum slide out from under the camera to the sides.
        val hidden = (1 - ((value - 0.25f) / 0.75f).coerceIn(0f, 1f)) * (smallWidth / 2f - dp(22))
        stripPicture.translationX = hidden
        stripMark.translationX = hidden
        stripSum.translationX = -hidden
        undo.isClickable = value > 1.7f
        drawOrnament(open)
        body.alpha = (value * 6).coerceIn(0f, 1f)
        body.invalidateOutline()
    }

    private fun extent(): Triple<Float, Float, Float> {
        fun between(a: Float, b: Float, t: Float) = a + (b - a) * t
        val small = shape.smallHeight.toFloat()
        val toCard = (level - 1).coerceIn(0f, 1f)
        // Past the end the spring shows in the height of the card and in the width of the strip.
        val beyond = (level - 2).coerceAtLeast(0f)
        val toStrip = if (size == Size.CARD) level.coerceIn(0f, 1f) else level.coerceIn(0f, 1.04f)
        val height = minOf(between(small, drawnHeight, toCard + beyond), maxOf(cardHeight, drawnHeight.toInt()).toFloat() + slack)
        return Triple(
            between(between(small, smallWidth.toFloat(), toStrip), shape.cardWidth.toFloat(), toCard),
            height,
            between(small / 2, 28 * density, toCard)
        )
    }

    /** A push upwards that starts on a button is still a push upwards. */
    override fun onInterceptTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                isSwiping = false
                downY = event.rawY
                onTouched()
            }
            MotionEvent.ACTION_MOVE ->
                if (event.rawY - downY < -dp(10) && !categories.canScrollFurther) {
                    isSwiping = true
                    animator?.cancel()
                    return true
                }
        }
        return false
    }

    /** The island goes after the finger, into the camera or back. */
    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        if (!isSwiping) return false
        val pushed = ((downY - event.rawY) / dp(150)).coerceIn(0f, 1f)
        when (event.actionMasked) {
            MotionEvent.ACTION_MOVE -> if (canMove()) apply(size.ordinal * (1 - pushed))
            MotionEvent.ACTION_UP -> {
                isSwiping = false
                if (pushed > 0.12f) onSwiped() else turnTo(size)
            }
            MotionEvent.ACTION_CANCEL -> {
                isSwiping = false
                turnTo(size)
            }
        }
        return true
    }

    @SuppressLint("ClickableViewAccessibility")
    private fun listen() {
        body.setOnClickListener { if (size == Size.CARD) onOpen() else onTurned() }
        body.setOnTouchListener { view, event ->
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    downX = event.rawX
                    downY = event.rawY
                }
                MotionEvent.ACTION_UP -> {
                    val x = event.rawX - downX
                    val y = event.rawY - downY
                    // Pulled down, the strip opens as if it was pressed.
                    if (y > dp(16) && size == Size.SMALL || Math.abs(x) < dp(16) && Math.abs(y) < dp(16)) view.performClick()
                }
            }
            true
        }
    }

    /** Pushed up, back into the camera. */
    var onSwiped: () -> Unit = {}

    /** The camera is somewhere else now. */
    var onRotated: () -> Unit = {}

    override fun onConfigurationChanged(newConfig: Configuration?) {
        super.onConfigurationChanged(newConfig)
        onRotated()
    }

    private fun text(size: Float, weight: Int, color: Int) = TextView(context).apply {
        textSize = size
        setTextColor(color)
        typeface = golos(context, weight)
        includeFontPadding = false
        maxLines = 1
        ellipsize = TextUtils.TruncateAt.END
    }

    companion object {
        internal const val INK = 0xFF1A1F1D.toInt()
        internal const val HONEY = 0xFFE3A23C.toInt()
        internal const val GREY = 0xFFB4BBB8.toInt()
        private val fonts = mutableMapOf<Int, Typeface>()

        /** The font of the app; it lies among the files of Flutter. */
        private fun golos(context: Context, weight: Int): Typeface = fonts.getOrPut(weight) {
            val plain = if (weight >= 600) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return@getOrPut plain
            try {
                Typeface.Builder(context.assets, "flutter_assets/assets/fonts/GolosText.ttf")
                    .setFontVariationSettings("'wght' $weight").build() ?: plain
            } catch (_: Exception) {
                plain
            }
        }
    }
}
