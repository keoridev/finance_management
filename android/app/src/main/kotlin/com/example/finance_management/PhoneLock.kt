package com.example.finance_management

import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.content.pm.PackageManager
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.hardware.fingerprint.FingerprintManager
import android.os.Build
import android.os.CancellationSignal
import android.view.WindowManager

/** The fingerprint, the face and the screen lock. The phone checks them itself. */
class PhoneLock(private val activity: Activity, private val window: SystemWindow) {

    private var isHiddenInRecents = false

    /** "ready", "empty" when nothing is added in the phone settings, or "none". */
    fun biometrics(): String {
        // The window of the system for it appeared in Android 9.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) return NONE
        if (Build.VERSION.SDK_INT == Build.VERSION_CODES.P) {
            if (!activity.packageManager.hasSystemFeature(PackageManager.FEATURE_FINGERPRINT)) return NONE
            @Suppress("DEPRECATION")
            val manager = activity.getSystemService(FingerprintManager::class.java) ?: return NONE
            @Suppress("DEPRECATION")
            return if (manager.hasEnrolledFingerprints()) READY else EMPTY
        }
        val manager = activity.getSystemService(BiometricManager::class.java) ?: return NONE
        val answer = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            manager.canAuthenticate(BiometricManager.Authenticators.BIOMETRIC_WEAK)
        } else {
            @Suppress("DEPRECATION")
            manager.canAuthenticate()
        }
        return when (answer) {
            BiometricManager.BIOMETRIC_SUCCESS -> READY
            BiometricManager.BIOMETRIC_ERROR_NONE_ENROLLED -> EMPTY
            else -> NONE
        }
    }

    fun askBiometrics(title: String, cancel: String, then: (Boolean) -> Unit) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) return then(false)
        var isAnswered = false
        fun answer(isOwner: Boolean) {
            if (isAnswered) return
            isAnswered = true
            then(isOwner)
        }
        val prompt = BiometricPrompt.Builder(activity)
            .setTitle(title)
            .setNegativeButton(cancel, activity.mainExecutor) { _, _ -> answer(false) }
        // A recognised face needs no extra tap.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) prompt.setConfirmationRequired(false)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            prompt.setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_WEAK)
        }
        prompt.build().authenticate(
            CancellationSignal(),
            activity.mainExecutor,
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult?) = answer(true)

                // Closed, or too many wrong fingers. One wrong finger does not end it.
                override fun onAuthenticationError(code: Int, message: CharSequence?) = answer(false)
            }
        )
    }

    fun hasScreenLock(): Boolean = keyguard().isDeviceSecure

    fun askScreenLock(title: String, then: (Boolean) -> Unit) {
        @Suppress("DEPRECATION")
        val question = keyguard().createConfirmDeviceCredentialIntent(title, null) ?: return then(false)
        if (!window.askYesNo(question, then)) then(false)
    }

    /** From Android 13 the picture is empty and screenshots still work. */
    fun hideInRecents(isHidden: Boolean) {
        isHiddenInRecents = isHidden
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) activity.setRecentsScreenshotEnabled(!isHidden)
    }

    /** Older phones can only forbid all the pictures, so that is done while leaving. */
    fun onPause() {
        if (isHiddenInRecents && Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            activity.window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
    }

    fun onResume() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            activity.window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
    }

    private fun keyguard() = activity.getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager

    private companion object {
        const val READY = "ready"
        const val EMPTY = "empty"
        const val NONE = "none"
    }
}
