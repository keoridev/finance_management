package com.example.finance_management.wear

import android.content.Context
import android.content.res.ColorStateList
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.RippleDrawable
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.widget.FrameLayout
import android.widget.ImageButton
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/** Everything that is drawn on the watch; what it does is in [WatchActivity]. */
class WatchScreen(context: Context) : FrameLayout(context) {
    var onSpeak: () -> Unit = {}
    var onButton: (title: String, amount: Double) -> Unit = { _, _ -> }
    var onUndo: () -> Unit = {}

    private val regular = font(500)
    private val bold = font(700)
    private val ring = RingView(context)
    private val title = text(13f, Ink.MUTED, regular)
    private val amount = text(32f, Color.WHITE, bold)
    private val note = text(12f, Ink.MUTED, regular)
    private val mic = ImageButton(context).apply {
        setImageResource(R.drawable.ic_mic)
        background = filled(Ink.HONEY, 100f)
        setOnClickListener { onSpeak() }
    }
    private val undo = text(14f, Color.WHITE, bold).apply {
        background = filled(Ink.RAISED, 14f)
        setPadding(dp(16), dp(9), dp(16), dp(9))
        setOnClickListener { onUndo() }
    }
    private val page = column().apply { gravity = Gravity.CENTER }
    private val more = column()
    private val scroll = ScrollView(context)

    init {
        setBackgroundColor(Color.BLACK)
        addView(ring, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
        page.addView(title)
        page.addView(amount, wide())
        page.addView(note, wide())
        page.addView(mic, LinearLayout.LayoutParams(dp(48), dp(48)).apply { topMargin = dp(8) })
        page.addView(undo, LinearLayout.LayoutParams(-2, -2).apply { topMargin = dp(10) })
        val all = column()
        all.addView(page)
        all.addView(more, wide())
        scroll.isVerticalScrollBarEnabled = false
        scroll.addView(all)
        addView(scroll, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
        // The crown scrolls what has the focus.
        scroll.isFocusableInTouchMode = true
        scroll.requestFocus()
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val height = MeasureSpec.getSize(heightMeasureSpec)
        val side = MeasureSpec.getSize(widthMeasureSpec) * 13 / 100
        // The first page takes the whole screen, the rest is under it.
        page.layoutParams = LinearLayout.LayoutParams(-1, height)
        page.setPadding(side, 0, side, 0)
        more.setPadding(side, 0, side, height / 4)
        super.onMeasure(widthMeasureSpec, heightMeasureSpec)
    }

    fun showBudget(budget: Budget, today: Long = Budget.dayNumber()) {
        val days = budget.daysLeft(today)
        val perDay = budget.perDay(today)
        ring.days = days ?: 0
        ring.celebrate(false)
        mic.contentDescription = budget.say("Сказать")
        if (days == null || perDay == 0L) {
            show(budget.say(if (days == null) "Откройте ARC Finance на телефоне" else "Свободных денег нет"),
                size = 17f, under = budget.untilWhen(today))
        } else {
            show(budget.sum(perDay.toDouble()), above = budget.say("Можно в день"), under = budget.untilWhen(today))
        }
        mic.visibility = View.VISIBLE
        fillMore(budget)
    }

    fun showWaiting(budget: Budget, text: String) = show(text, above = budget.say("Записываю"), size = 20f)

    fun showDone(budget: Budget, told: String) {
        show(told, above = budget.say("Записано"), size = 20f)
        undo.text = budget.say("Отменить")
        undo.visibility = View.VISIBLE
        ring.celebrate(true)
    }

    fun showNotice(text: String, above: String = "") = show(text, above = above, size = 16f)

    private fun show(main: String, above: String = "", under: String = "", size: Float = 32f) {
        scroll.scrollTo(0, 0)
        title.text = above
        title.visibility = if (above.isEmpty()) View.GONE else View.VISIBLE
        amount.text = main
        amount.maxLines = if (size > 30f) 1 else 3
        amount.setAutoSizeTextTypeUniformWithConfiguration(12, size.toInt(), 1, TypedValue.COMPLEX_UNIT_SP)
        amount.layoutParams = wide().apply { height = dp(if (size > 30f) 42 else 64) }
        note.text = under
        note.visibility = if (under.isEmpty()) View.GONE else View.VISIBLE
        mic.visibility = View.GONE
        undo.visibility = View.GONE
        more.visibility = View.GONE
    }

    private fun fillMore(budget: Budget) {
        more.removeAllViews()
        more.visibility = if (budget.buttons.isEmpty()) View.GONE else View.VISIBLE
        more.addView(text(13f, Ink.MUTED, regular).apply { text = budget.say("Частые траты") }, wide())
        for ((name, sum) in budget.buttons) {
            val row = LinearLayout(context).apply {
                background = filled(Ink.RAISED, 16f)
                setPadding(dp(14), 0, dp(14), 0)
                gravity = Gravity.CENTER_VERTICAL
                minimumHeight = dp(48)
                setOnClickListener { onButton(name, sum) }
            }
            row.addView(text(14f, Color.WHITE, regular).apply { text = name; gravity = Gravity.START; maxLines = 1 },
                LinearLayout.LayoutParams(0, -2, 1f))
            row.addView(text(14f, Ink.HONEY, bold).apply { text = budget.sum(sum); maxLines = 1 })
            more.addView(row, wide().apply { topMargin = dp(6) })
        }
    }

    private fun font(weight: Int): Typeface =
        Typeface.Builder(context.assets, "GolosText.ttf").setFontVariationSettings("'wght' $weight").build()
            ?: Typeface.create(Typeface.DEFAULT, if (weight > 600) Typeface.BOLD else Typeface.NORMAL)

    private fun text(size: Float, ink: Int, face: Typeface) = TextView(context).apply {
        setTextSize(TypedValue.COMPLEX_UNIT_SP, size)
        setTextColor(ink)
        typeface = face
        gravity = Gravity.CENTER
        ellipsize = android.text.TextUtils.TruncateAt.END
    }

    private fun column() = LinearLayout(context).apply { orientation = LinearLayout.VERTICAL }

    private fun wide() = LinearLayout.LayoutParams(-1, -2)

    private fun filled(ink: Int, corner: Float) = RippleDrawable(
        ColorStateList.valueOf(0x33FFFFFF),
        GradientDrawable().apply {
            setColor(ink)
            cornerRadius = dp(1) * corner
        },
        null
    )

    private fun dp(value: Int): Int = (value * resources.displayMetrics.density).toInt()
}
