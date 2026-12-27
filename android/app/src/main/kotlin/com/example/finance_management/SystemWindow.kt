package com.example.finance_management

import android.app.Activity
import android.content.Intent

/** Opens a window of the system and waits for its answer, one at a time. */
class SystemWindow(private val activity: Activity) {

    private var onAnswer: ((Boolean, Intent?) -> Unit)? = null

    /**
     * Calls [then] with the answer, or with null when the window was closed.
     * False when the phone has no such window; [then] is not called then.
     */
    fun ask(intent: Intent, then: (Intent?) -> Unit): Boolean =
        open(intent) { isOk, data -> then(if (isOk) data else null) }

    /** For a window that answers only yes or no. */
    fun askYesNo(intent: Intent, then: (Boolean) -> Unit): Boolean = open(intent) { isOk, _ -> then(isOk) }

    private fun open(intent: Intent, then: (Boolean, Intent?) -> Unit): Boolean {
        // The answer to the previous window, if it never came.
        val previous = onAnswer
        onAnswer = null
        previous?.invoke(false, null)
        return try {
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQUEST)
            onAnswer = then
            true
        } catch (_: Exception) {
            false
        }
    }

    fun onResult(request: Int, code: Int, data: Intent?): Boolean {
        if (request != REQUEST) return false
        val then = onAnswer
        onAnswer = null
        then?.invoke(code == Activity.RESULT_OK, data)
        return true
    }

    companion object {
        private const val REQUEST = 7301
    }
}
