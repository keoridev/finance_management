package com.example.finance_management

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.widget.Toast
import java.io.File

/**
 * Takes what another app shares, without any permission: copies the file while
 * the right to read it is still ours and hands over to the single MainActivity.
 */
class ShareActivity : Activity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val open = Intent(this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        try {
            if (fill(open)) startActivity(open) else fail()
        } catch (_: Exception) {
            fail()
        }
        finish()
    }

    private fun fill(open: Intent): Boolean {
        if (intent?.action != Intent.ACTION_SEND) return false
        @Suppress("DEPRECATION")
        val uri = intent.getParcelableExtra<android.net.Uri>(Intent.EXTRA_STREAM)
        if (uri != null) {
            val type = intent.type ?: contentResolver.getType(uri) ?: return false
            val folder = File(cacheDir, "shared").apply { mkdirs() }
            folder.listFiles()?.forEach { it.delete() }
            val file = File(folder, if (type == "application/pdf") "shared.pdf" else "shared.img")
            var size = 0L
            contentResolver.openInputStream(uri)?.use { input ->
                file.outputStream().use { output ->
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        val read = input.read(buffer)
                        if (read < 0) break
                        size += read
                        if (size > MAX_BYTES) return false
                        output.write(buffer, 0, read)
                    }
                }
            } ?: return false
            open.putExtra(EXTRA_FILE, file.absolutePath)
            return true
        }
        val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()
        if (text.isNullOrBlank()) return false
        open.putExtra(EXTRA_TEXT, text.take(4000))
        return true
    }

    private fun fail() = Toast.makeText(this, "Не получилось открыть этот файл", Toast.LENGTH_LONG).show()

    companion object {
        const val EXTRA_FILE = "arc_shared_file"
        const val EXTRA_TEXT = "arc_shared_text"
        private const val MAX_BYTES = 20L * 1024 * 1024
    }
}
