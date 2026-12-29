package com.example.finance_management

import android.animation.Animator
import android.animation.AnimatorSet
import android.animation.ObjectAnimator
import android.animation.StateListAnimator
import android.animation.TimeInterpolator
import android.view.View
import android.view.animation.PathInterpolator
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.sin

/** How the island moves. Everything is short and answers something that has happened. */
internal object IslandMotion {
    private const val DAMPING = 10f
    private const val SWING = 8f

    /** Passes the end by two hundredths and comes back, like felt that was pressed. */
    val spring = TimeInterpolator { t ->
        if (t >= 1f) 1f
        else 1f - exp(-DAMPING * t) * (cos(SWING * t) + DAMPING / SWING * sin(SWING * t))
    }

    /** Back into the camera. */
    val leaving = PathInterpolator(0.5f, 0f, 0.75f, 0.4f)

    /** Leans the head: a question. */
    fun wonder(view: View) = move(view, View.ROTATION, 560, 0f, -16f, 10f, -4f, 0f)

    /** A small jump: done. */
    fun hop(view: View, height: Float) = move(view, View.TRANSLATION_Y, 420, 0f, -height, 0f, -height / 4, 0f)

    /** No. */
    fun shake(view: View, width: Float) = move(view, View.TRANSLATION_X, 380, 0f, -width, width, -width / 2, width / 3, 0f)

    /** Twice, and then it is quiet. */
    fun call(view: View) {
        for (side in listOf(View.SCALE_X, View.SCALE_Y)) move(view, side, 1100, 1f, 1.3f, 1f, 1.3f, 1f)
    }

    private fun move(view: View, what: android.util.Property<View, Float>, time: Long, vararg way: Float) {
        ObjectAnimator.ofFloat(view, what, *way).apply { duration = time }.start()
    }

    /** A button gives way under the finger. */
    fun press() = StateListAnimator().apply {
        fun to(scale: Float, time: Long): Animator = AnimatorSet().apply {
            playTogether(listOf("scaleX", "scaleY").map {
                ObjectAnimator().apply {
                    setPropertyName(it)
                    setFloatValues(scale)
                    duration = time
                }
            })
        }
        addState(intArrayOf(android.R.attr.state_pressed), to(0.95f, 90))
        addState(intArrayOf(), to(1f, 180))
    }
}
