package com.example.finance_management

import android.content.Context
import android.net.Uri
import android.util.Log
import com.google.android.gms.tasks.Tasks
import com.google.android.gms.wearable.CapabilityClient
import com.google.android.gms.wearable.DataEvent
import com.google.android.gms.wearable.DataEventBuffer
import com.google.android.gms.wearable.DataMap
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable
import com.google.android.gms.wearable.WearableListenerService
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/** Talks to the app in android/wear. Phones without Google services have no watch. */
object WatchLink {
    private const val TAG = "WatchLink"

    /** The sum for a day and the frequent payments; the days are counted by the watch. */
    fun push(context: Context) {
        val store = WidgetStore(context)
        val buttons = (0 until 4).mapNotNull { i ->
            val title = store.string("arc_widget_btn_${i}_title") ?: return@mapNotNull null
            store.amount("arc_widget_btn_${i}_amount")?.let { title to it.toString() }
        }
        put(context, "/arc/budget") {
            it.putLong("free", store.free)
            it.putLong("until", store.until)
            it.putBoolean("toSalary", store.isToSalary)
            it.putBoolean("isHidden", store.areSumsHidden)
            it.putBoolean("isKyrgyz", store.string("arc_language") == "ky")
            it.putStringArray("titles", buttons.map { b -> b.first }.toTypedArray())
            it.putStringArray("sums", buttons.map { b -> b.second }.toTypedArray())
        }
    }

    fun put(context: Context, path: String, fill: (DataMap) -> Unit) {
        try {
            val request = PutDataMapRequest.create(path).apply { fill(dataMap) }.asPutDataRequest().setUrgent()
            Wearable.getDataClient(context).putDataItem(request)
                .addOnFailureListener { Log.d(TAG, "No watch: ${it.message}") }
        } catch (t: Throwable) {
            Log.w(TAG, "Not sent to the watch", t)
        }
    }

    fun delete(context: Context, uri: Uri) {
        Wearable.getDataClient(context).deleteDataItems(uri)
    }

    /** «app» when ours is on the watch, «watch» when only the watch is there, or «none». */
    fun status(context: Context, then: (String) -> Unit) {
        try {
            Wearable.getCapabilityClient(context).getCapability("arc_watch", CapabilityClient.FILTER_ALL)
                .addOnFailureListener { then("none") }
                .addOnSuccessListener { found ->
                    if (found.nodes.isNotEmpty()) return@addOnSuccessListener then("app")
                    Wearable.getNodeClient(context).connectedNodes
                        .addOnFailureListener { then("none") }
                        .addOnSuccessListener { then(if (it.isEmpty()) "none" else "watch") }
                }
        } catch (t: Throwable) {
            Log.w(TAG, "The watch is not known", t)
            then("none")
        }
    }
}

/** Phrases from the watch are written down with the app closed, as from the shade. */
class WatchListener : WearableListenerService() {

    override fun onDataChanged(events: DataEventBuffer) {
        for (event in events) {
            if (event.type != DataEvent.TYPE_CHANGED) continue
            val uri = event.dataItem.uri
            val path = uri.path ?: continue
            val map = DataMapItem.fromDataItem(event.dataItem).dataMap
            when {
                path.startsWith("/arc/phrase/") -> {
                    // Taken away first: the same phrase must not be recorded twice.
                    val isTaken = runCatching {
                        Tasks.await(Wearable.getDataClient(this).deleteDataItems(uri), 5, TimeUnit.SECONDS)
                    }.getOrDefault(0) > 0
                    if (isTaken) record(path.substringAfterLast('/'), map.getString("text", ""), map.getLong("at"))
                }
                path.startsWith("/arc/undo/") -> {
                    PhraseRecorder.undo(this, map.getStringArray("ids")?.toList().orEmpty())
                    WatchLink.delete(this, uri)
                }
            }
        }
    }

    /** The service lives while this thread waits. */
    private fun record(id: String, text: String, at: Long) {
        val isDone = CountDownLatch(1)
        PhraseRecorder.record(this, text, at) { answer ->
            WatchLink.put(this, "/arc/told/$id") {
                it.putString("told", answer.told)
                it.putStringArray("ids", answer.ids.toTypedArray())
            }
            isDone.countDown()
        }
        isDone.await(12, TimeUnit.SECONDS)
    }
}
