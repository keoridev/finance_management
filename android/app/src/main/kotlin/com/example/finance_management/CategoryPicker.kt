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
 * «Ещё».
 */
@SuppressLint("ViewConstructor")
class CategoryPicker(
    context: Context,
    private val color: Int,
    private val text: (Float, Int, Int) -> TextView,
    private val onChoose: (Choice) -> Unit,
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

    fun show(note: IslandNote) {
        this.note = note
        visibility = if (note.isAsked || note.category != null) View.VISIBLE else View.GONE
        if (note.isAsked) offer(note.choices, isWhole = false) else note.category?.let(::name)
    }

    /** One line: what it is and that it can be changed. */
    private fun name(category: Choice) {
        list.removeAllViews()
        val line = chip(category)
        line.addView(text(14f, 600, color).apply { setText(context.tr("Изменить")) })
        line.contentDescription = "${category.name}. ${context.tr("Изменить")}"
        line.setOnClickListener {
            offer(note?.choices.orEmpty(), isWhole = false)
            onResized()
        }
        list.addView(line, wide())
    }

    private fun offer(choices: List<Choice>, isWhole: Boolean) {
        list.removeAllViews()
        scrollTo(0, 0)
        val isCut = !isWhole && choices.size > ROOM
        val chips = (if (isCut) choices.take(ROOM - 1) else choices).map { choice ->
            chip(choice).apply {
                contentDescription = choice.name
                setOnClickListener { onChoose(choice) }
            }
        }.toMutableList()
        if (isCut) {
            chips += plain().apply {
                gravity = Gravity.CENTER
                addView(text(14f, 600, color).apply { setText(context.tr("Ещё")) })
                contentDescription = context.tr("Ещё")
                setOnClickListener {
                    offer(choices, isWhole = true)
                    onResized()
                }
            }
        }
        for ((i, pair) in chips.chunked(2).withIndex()) {
            val row = LinearLayout(context)
            row.addView(pair[0], half())
            row.addView(pair.getOrNull(1) ?: View(context), half().apply { marginStart = dp(8) })
            list.addView(row, wide().apply { if (i > 0) topMargin = dp(8) })
        }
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

    private fun chip(choice: Choice) = plain().apply {
        icon(choice)?.let {
            addView(it, LinearLayout.LayoutParams(dp(20), LinearLayout.LayoutParams.WRAP_CONTENT).apply { marginEnd = dp(8) })
        }
        addView(
            text(14f, 500, Color.WHITE).apply {
                setText(choice.name)
                maxLines = 2
            },
            LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        )
    }

    /** The icons are a font among the files of Flutter, only with those the app uses. */
    private fun icon(choice: Choice): TextView? {
        val font = icons(context) ?: return null
        val sign = String(Character.toChars(choice.icon))
        val view = text(20f, 400, choice.color)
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
