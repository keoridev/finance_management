package com.example.finance_management

import android.app.Activity
import android.content.Intent
import androidx.core.content.FileProvider
import java.io.File

/** Lets the app chosen in «Поделиться» read the one file given to it. */
class SharedFiles : FileProvider() {
    companion object {
        private const val FOLDER = "outgoing"

        /** Opens the system window with the apps that take a file of this [type]. */
        fun share(activity: Activity, name: String, type: String, bytes: ByteArray): Boolean {
            val folder = File(activity.cacheDir, FOLDER).apply { mkdirs() }
            // The files given away before are of no use now.
            folder.listFiles()?.forEach { it.delete() }
            val file = File(folder, File(name).name)
            file.writeBytes(bytes)
            val uri = getUriForFile(activity, "${activity.packageName}.files", file)
            val send = Intent(Intent.ACTION_SEND)
                .setType(type)
                .putExtra(Intent.EXTRA_STREAM, uri)
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            // The preview in the window needs the right too.
            send.clipData = android.content.ClipData.newRawUri(name, uri)
            activity.startActivity(
                Intent.createChooser(send, null).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            )
            return true
        }
    }
}
