package com.example.finance_management.wear

import android.animation.ValueAnimator
import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.view.View
import android.view.animation.DecelerateInterpolator
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.sin

/**
 * «Кочкор мүйүз» along the edge of the watch: one for every day the money has
 * to last. The days that are over are dim. A record colours the ring green.
 */
class RingView(context: Context) : View(context) {
    var days = 0
        set(value) {
            field = value
            invalidate()
        }

    /** From 0 to 1: how much of the ring is green. */
    private var done = 0f
    private var animator: ValueAnimator? = null

    private val ground = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Ink.GROUND }
    private val line = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeCap = Paint.Cap.ROUND
        strokeJoin = Paint.Join.ROUND
    }
    private var horns = Path()

    fun celebrate(isOn: Boolean) {
        animator?.cancel()
        // It ends at once when animations are switched off on the watch.
        animator = ValueAnimator.ofFloat(done, if (isOn) 1f else 0f).apply {
            duration = if (isOn) 650 else 250
            interpolator = DecelerateInterpolator()
            addUpdateListener {
                done = it.animatedValue as Float
                invalidate()
            }
            start()
        }
    }

    override fun onDetachedFromWindow() {
        animator?.cancel()
        super.onDetachedFromWindow()
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        val size = min(w, h).toFloat()
        horns = hornsPath(size * 0.082f, size * 0.062f)
        line.strokeWidth = size * 0.0085f
    }

    override fun onDraw(canvas: Canvas) {
        val size = min(width, height).toFloat()
        val x = width / 2f
        val y = height / 2f
        canvas.drawCircle(x, y, size / 2 * 0.845f, ground)
        val count = Budget.MOST_DAYS
        for (i in 0 until count) {
            line.color = if (i < done * count) Ink.GREEN else if (i < days) Ink.HONEY else Ink.RAISED
            canvas.save()
            canvas.rotate(360f * i / count, x, y)
            canvas.translate(x, y - size / 2 + size * 0.012f)
            canvas.drawPath(horns, line)
            canvas.restore()
        }
    }

    companion object {
        /** The same ornament as in the app and on the iPhone. Its middle is 0. */
        fun hornsPath(width: Float, height: Float): Path {
            val path = Path()
            val radius = min(width * 0.20f, height * 0.32f)
            for (side in listOf(-1f, 1f)) {
                val x = side * width * 0.27f
                val y = height * 0.38f
                path.moveTo(0f, height)
                path.quadTo(0f, height * 0.62f, x - side * radius, y)
                for (step in 1..24) {
                    val t = step / 24f
                    val angle = PI + t * 1.35 * 2 * PI
                    val r = radius * (1 - 0.8f * t)
                    path.lineTo(x + side * r * cos(angle).toFloat(), y + r * sin(angle).toFloat())
                }
            }
            return path
        }
    }
}

/** The colours of the widgets on the phone, res/values/colors.xml. */
object Ink {
    const val GROUND = 0xFF0E2429.toInt()
    const val RAISED = 0xFF21454D.toInt()
    const val HONEY = 0xFFF0B04A.toInt()
    const val GREEN = 0xFF8BD3A0.toInt()
    const val MUTED = 0xFF9DB7BA.toInt()
}
