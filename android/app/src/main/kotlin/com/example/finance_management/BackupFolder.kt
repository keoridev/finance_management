package com.example.finance_management

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document

/** The folder the person has chosen for the copies that are made by themselves. */
object BackupFolder {
    const val TYPE = "application/json"
    private const val PREFS = "arc_backup"
    private const val KEY = "folder"
    private const val RIGHTS =
        Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION

    /** Ours only: whatever else lies in the folder is never touched. */
    private val COPY = Regex("arc-finance-\\d{4}-\\d{2}-\\d{2}-\\d{4}\\.json")

    /** Keeps the right to write there after a restart. Returns the name of the folder. */
    fun remember(context: Context, tree: Uri): String {
        val resolver = context.contentResolver
        resolver.takePersistableUriPermission(tree, RIGHTS)
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        prefs.getString(KEY, null)?.takeIf { it != tree.toString() }?.let {
            try {
                resolver.releasePersistableUriPermission(Uri.parse(it), RIGHTS)
            } catch (_: SecurityException) {
                // It was taken away already.
            }
        }
        prefs.edit().putString(KEY, tree.toString()).apply()
        val folder = DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
        val name = resolver.query(folder, arrayOf(Document.COLUMN_DISPLAY_NAME), null, null, null)?.use {
            if (it.moveToFirst()) it.getString(0) else null
        }
        return name ?: tree.lastPathSegment.orEmpty().substringAfterLast(':').substringAfterLast('/')
    }

    /** Writes a copy and leaves only the [keep] newest. */
    fun write(context: Context, name: String, text: String, keep: Int): Boolean {
        val saved = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, null) ?: return false
        val tree = Uri.parse(saved)
        val resolver = context.contentResolver
        val root = DocumentsContract.getTreeDocumentId(tree)
        val folder = DocumentsContract.buildDocumentUriUsingTree(tree, root)
        val file = DocumentsContract.createDocument(resolver, folder, TYPE, name) ?: return false
        writeText(context, file, text)

        val copies = mutableListOf<Pair<String, String>>()
        resolver.query(
            DocumentsContract.buildChildDocumentsUriUsingTree(tree, root),
            arrayOf(Document.COLUMN_DISPLAY_NAME, Document.COLUMN_DOCUMENT_ID), null, null, null
        )?.use {
            while (it.moveToNext()) {
                val found = it.getString(0) ?: continue
                if (COPY.matches(found)) copies += found to it.getString(1)
            }
        }
        for ((_, id) in surplus(copies, keep)) {
            try {
                DocumentsContract.deleteDocument(resolver, DocumentsContract.buildDocumentUriUsingTree(tree, id))
            } catch (_: Exception) {
                // The new copy is written: an old one that stays does no harm.
            }
        }
        return true
    }

    /** The date is in the name, so the names sort by it. */
    fun surplus(copies: List<Pair<String, String>>, keep: Int): List<Pair<String, String>> =
        copies.sortedByDescending { it.first }.drop(keep.coerceAtLeast(1))

    fun writeText(context: Context, file: Uri, text: String) = write(context, file, text.toByteArray())

    fun write(context: Context, file: Uri, bytes: ByteArray) {
        // «wt» cuts off the tail of a longer file that is written over.
        val output = context.contentResolver.openOutputStream(file, "wt")
            ?: throw java.io.IOException("No stream for the file")
        output.use { it.write(bytes) }
    }
}
