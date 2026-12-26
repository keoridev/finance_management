package com.example.finance_management

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_DEFAULT
import android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_DISABLED
import android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED

/**
 * The icon on the home screen. Each one is an activity-alias of MainActivity in
 * the manifest, and only the chosen one is enabled.
 */
object AppIcon {
    private const val FIRST = "capybara"
    private val aliases = mapOf(
        FIRST to "DefaultIcon",
        "kalpak" to "KalpakIcon",
        "tunduk" to "TundukIcon",
        "coin" to "CoinIcon",
    )

    private fun component(context: Context, alias: String) =
        ComponentName(context.packageName, "com.example.finance_management.$alias")

    fun current(context: Context): String = aliases.entries.firstOrNull { (name, alias) ->
        name != FIRST && context.packageManager.getComponentEnabledSetting(component(context, alias)) ==
            COMPONENT_ENABLED_STATE_ENABLED
    }?.key ?: FIRST

    /** False when there is no such icon or the phone did not let it change. */
    fun choose(context: Context, name: String): Boolean {
        val chosen = aliases[name] ?: return false
        if (name == current(context)) return true
        return try {
            // The new one comes first: without any the app would leave the home screen.
            set(context, chosen, if (name == FIRST) COMPONENT_ENABLED_STATE_DEFAULT else COMPONENT_ENABLED_STATE_ENABLED)
            for (alias in aliases.values) if (alias != chosen) set(context, alias, COMPONENT_ENABLED_STATE_DISABLED)
            true
        } catch (_: SecurityException) {
            false
        }
    }

    private fun set(context: Context, alias: String, state: Int) {
        try {
            context.packageManager.setComponentEnabledSetting(
                component(context, alias), state, PackageManager.DONT_KILL_APP
            )
        } catch (_: IllegalArgumentException) {
            // A debug build has no alias for the first icon.
        }
    }
}
