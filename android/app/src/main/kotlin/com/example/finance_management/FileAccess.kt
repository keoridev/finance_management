package com.example.finance_management

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import java.io.File

/**
 * Files the person picks in the system window. It needs no permission: the
 * system gives the right to the picked file only.
 */
class FileAccess(private val activity: Activity) {

    private var onPicked: ((Uri?) -> Unit)? = null

    /** Calls [then] with the file, or with null when the window was closed. */
    fun open(types: Array<String>, then: (Uri?) -> Unit) = start(
        Intent(Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType(types.singleOrNull() ?: "*/*")
            .putExtra(Intent.EXTRA_MIME_TYPES, types),
        then
    )

    /** Asks where to put a new file called [name]. */
    fun create(name: String, then: (Uri?) -> Unit) = start(
        Intent(Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType(BackupFolder.TYPE)
            .putExtra(Intent.EXTRA_TITLE, name),
        then
    )

    /** Asks for a folder the app may write to from now on. */
    fun openFolder(then: (Uri?) -> Unit) = start(
        Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).addFlags(
            Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
        ),
        then
    )

    private fun start(intent: Intent, then: (Uri?) -> Unit) {
        // The answer to the previous window, if it never came.
        onPicked?.invoke(null)
        onPicked = then
        try {
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQUEST)
        } catch (_: Exception) {
            onPicked = null
            then(null)
        }
    }

    fun onResult(request: Int, code: Int, data: Intent?): Boolean {
        if (request != REQUEST) return false
        val then = onPicked
        onPicked = null
        then?.invoke(if (code == Activity.RESULT_OK) data?.data else null)
        return true
    }

    companion object {
        private const val REQUEST = 7301
        private const val MAX_BYTES = 20L * 1024 * 1024

        /** Copies what another app gives into our cache. Null when it is too big. */
        fun copyToCache(context: Context, uri: Uri, name: String): File? {
            val folder = File(context.cacheDir, "shared").apply { mkdirs() }
            folder.listFiles()?.forEach { it.delete() }
            val file = File(folder, name)
            var size = 0L
            context.contentResolver.openInputStream(uri)?.use { input ->
                file.outputStream().use { output ->
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        val read = input.read(buffer)
                        if (read < 0) break
                        size += read
                        if (size > MAX_BYTES) return null
                        output.write(buffer, 0, read)
                    }
                }
            } ?: return null
            return file
        }
    }
}
