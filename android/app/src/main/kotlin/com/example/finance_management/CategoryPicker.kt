package com.example.finance_management

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.RippleDrawable
import android.content.res.ColorStateList
import android.view.Gravity
import android.view.View
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/**
 * The categories in the island. A known one is a single line that can be
 * changed; an unknown one is asked for: the likely ones first, the rest behind
 * «Ещё». Money lent to somebody and a bill of friends go into the debts from here
 * too.
 */
@SuppressLint("ViewConstructor")
class CategoryPicker(
    context: Context,
    private val color: Int,
    private val text: (Float, Int, Int) -> TextView,
    private val onChoose: (Choice) -> Unit,
    /** Null takes it back. */
    private val onSettle: (Offer?) -> Unit,
    private val onResized: () -> Unit
) : ScrollView(context) {
    private val density = resources.displayMetrics.density
    private fun dp(value: Int) = (value * density).toInt()
    private val list = LinearLayout(context).apply { orientation = LinearLayout.VERTICAL }
    private var note: IslandNote? = null

    init {
        isVerticalScrollBarEnabled = false
        isFillViewport = true
        addView(list)
    }

    val canScrollFurther get() = visibility == View.VISIBLE && canScrollVertically(1)

    /** Several things to choose from are shown. */
    var isOffering = false
        private set

    fun show(note: IslandNote) {
        this.note = note
        val isEmpty = !note.isAsked && note.category == null && note.settled == null
        visibility = if (isEmpty) View.GONE else View.VISIBLE
        when {
            note.settled != null -> fill(false, line(note.settled.icon, note.settled.told, "Убрать") { onSettle(null) })
            note.isAsked -> offer(isWhole = false)
            note.category != null -> name(note, note.category)
            else -> fill(false)
        }
    }

    /** What it is and that it can be changed; under it what else can be done. */
    private fun name(note: IslandNote, category: Choice) {
        val change = line(category.icon, category.name, "Изменить", category.color) {
            offer(isWhole = false)
            onResized()
        }
        val more = when {
            note.debt != null -> line(note.debt.icon, note.debt.name) { onSettle(note.debt) }
            note.splits.isNotEmpty() -> line(note.splits[0].icon, context.tr("Разделить счёт")) {
                pair(note.splits.map { part ->
                    chip(part.icon, part.name, color, part.part).apply { setOnClickListener { onSettle(part) } }
                })
                onResized()
            }
            else -> null
        }
        fill(false, *listOfNotNull(change, more).toTypedArray())
    }

    private fun offer(isWhole: Boolean) {
        val note = note ?: return
        val chips = mutableListOf<View>()
        note.debt?.let { debt ->
            chips += chip(debt.icon, debt.name, color).apply { setOnClickListener { onSettle(debt) } }
        }
        val room = ROOM - chips.size
        val isCut = !isWhole && note.choices.size > room
        for (choice in if (isCut) note.choices.take(room - 1) else note.choices) {
            chips += chip(choice.icon, choice.name, choice.color).apply { setOnClickListener { onChoose(choice) } }
        }
        if (isCut) {
            chips += plain().apply {
                gravity = Gravity.CENTER
                addView(text(14f, 600, color).apply { setText(context.tr("Ещё")) })
                contentDescription = context.tr("Ещё")
                setOnClickListener {
                    offer(isWhole = true)
                    onResized()
                }
            }
        }
        pair(chips)
    }

    /** Two in a row. */
    private fun pair(chips: List<View>) = fill(true, *chips.chunked(2).map { pair ->
        LinearLayout(context).apply {
            addView(pair[0], half())
            addView(pair.getOrNull(1) ?: View(context), half().apply { marginStart = dp(8) })
        }
    }.toTypedArray())

    private fun fill(isOffering: Boolean, vararg rows: View) {
        this.isOffering = isOffering
        list.removeAllViews()
        scrollTo(0, 0)
        for ((i, row) in rows.withIndex()) list.addView(row, wide().apply { if (i > 0) topMargin = dp(8) })
    }

    /** The whole width, with the word for what a press does. */
    private fun line(icon: Int, name: String, action: String = "", tint: Int = color, onPress: () -> Unit) =
        chip(icon, name, tint).apply {
            if (action.isNotEmpty()) {
                val word = context.tr(action)
                addView(text(14f, 600, this@CategoryPicker.color).apply { setText(word) })
                contentDescription = "$name. $word"
            }
            setOnClickListener { onPress() }
        }

    /** Not higher than four rows and a half: the half tells that there is more. */
    override fun onMeasure(width: Int, height: Int) =
        super.onMeasure(width, MeasureSpec.makeMeasureSpec(dp(228), MeasureSpec.AT_MOST))

    private fun wide() = LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT
    )

    private fun half() = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.MATCH_PARENT, 1f)

    private fun plain() = LinearLayout(context).apply {
        gravity = Gravity.CENTER_VERTICAL
        minimumHeight = dp(44)
        setPadding(dp(12), dp(4), dp(12), dp(4))
        val shape = GradientDrawable().apply { cornerRadius = dp(14).toFloat(); setColor(GROUND) }
        stateListAnimator = IslandMotion.press()
        background = RippleDrawable(ColorStateList.valueOf(0x33FFFFFF), shape, null)
        accessibilityDelegate = object : AccessibilityDelegate() {
            override fun onInitializeAccessibilityNodeInfo(
                host: View, info: android.view.accessibility.AccessibilityNodeInfo
            ) {
                super.onInitializeAccessibilityNodeInfo(host, info)
                info.className = Button::class.java.name
            }
        }
    }

    private fun chip(icon: Int, name: String, tint: Int, part: String = "") = plain().apply {
        contentDescription = listOf(name, part).filter { it.isNotEmpty() }.joinToString(", ")
        sign(icon, tint)?.let {
            addView(it, LinearLayout.LayoutParams(dp(20), LinearLayout.LayoutParams.WRAP_CONTENT).apply { marginEnd = dp(8) })
        }
        val words = LinearLayout(context).apply { orientation = LinearLayout.VERTICAL }
        words.addView(text(14f, 500, Color.WHITE).apply {
            setText(name)
            maxLines = 2
        })
        if (part.isNotEmpty()) words.addView(text(13f, 400, IslandView.GREY).apply { setText(part) })
        addView(words, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f))
    }

    /** The icons are a font among the files of Flutter, only with those the app uses. */
    private fun sign(icon: Int, tint: Int): TextView? {
        val font = icons(context) ?: return null
        val sign = String(Character.toChars(icon))
        val view = text(20f, 400, tint)
        view.typeface = font
        // As big as the place for it, whatever size of letters is set in the phone.
        view.setTextSize(android.util.TypedValue.COMPLEX_UNIT_PX, dp(20).toFloat())
        view.text = sign
        view.importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
        return view.takeIf { it.paint.hasGlyph(sign) }
    }

    companion object {
        private const val ROOM = 6
        internal const val GROUND = 0xFF262A29.toInt()
        private var font: Typeface? = null

        private fun icons(context: Context): Typeface? = font ?: try {
            Typeface.createFromAsset(context.assets, "flutter_assets/fonts/MaterialIcons-Regular.otf").also { font = it }
        } catch (_: Exception) {
            null
        }
    }
}
