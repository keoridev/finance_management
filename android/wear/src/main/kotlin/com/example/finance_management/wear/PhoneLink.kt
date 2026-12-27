package com.example.finance_management.wear

import android.content.ComponentName
import android.content.Context
import android.net.Uri
import android.util.Log
import androidx.wear.tiles.TileService
import androidx.wear.watchface.complications.datasource.ComplicationDataSourceUpdateRequester
import com.google.android.gms.wearable.DataClient
import com.google.android.gms.wearable.DataEvent
import com.google.android.gms.wearable.DataEventBuffer
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable
import com.google.android.gms.wearable.WearableListenerService
import java.util.UUID

/**
 * The phone keeps the money and understands the phrases, the watch only sends
 * them. A phrase is a data item, not a message: said away from the phone, it
 * arrives when the two meet again.
 */
class PhoneLink(private val context: Context) : DataClient.OnDataChangedListener {
    /** [told] is ready to be shown; without [ids] nothing was recorded. */
    class Answer(val told: String, val ids: List<String>)

    var onAnswer: ((Answer) -> Unit)? = null
    var onBudget: (() -> Unit)? = null
    private val client = Wearable.getDataClient(context)
    private var asked: String? = null

    fun start() {
        client.addListener(this)
        // The phone could have told it while the app of the watch was not there yet.
        client.getDataItems(Uri.parse("wear://*$BUDGET")).addOnSuccessListener { items ->
            items.firstOrNull()?.let { take(DataMapItem.fromDataItem(it).dataMap) }
            items.release()
        }
    }

    fun stop() {
        client.removeListener(this)
    }

    fun send(text: String) {
        val id = UUID.randomUUID().toString()
        asked = id
        put("/arc/phrase/$id") { it.putString("text", text) }
    }

    fun undo(ids: List<String>) = put("/arc/undo/${UUID.randomUUID()}") { it.putStringArray("ids", ids.toTypedArray()) }

    private fun put(path: String, fill: (com.google.android.gms.wearable.DataMap) -> Unit) {
        val request = PutDataMapRequest.create(path).apply {
            fill(dataMap)
            dataMap.putLong("at", System.currentTimeMillis())
        }
        client.putDataItem(request.asPutDataRequest().setUrgent())
            .addOnFailureListener { Log.w("PhoneLink", "Not sent: $path", it) }
    }

    override fun onDataChanged(events: DataEventBuffer) {
        for (event in events) {
            if (event.type != DataEvent.TYPE_CHANGED) continue
            val path = event.dataItem.uri.path ?: continue
            val map = DataMapItem.fromDataItem(event.dataItem).dataMap
            when {
                path == BUDGET -> take(map)
                path == "/arc/told/$asked" -> {
                    onAnswer?.invoke(Answer(map.getString("told", ""), map.getStringArray("ids")?.toList().orEmpty()))
                    client.deleteDataItems(event.dataItem.uri)
                }
            }
        }
    }

    private fun take(map: com.google.android.gms.wearable.DataMap) {
        Budget.save(context, map)
        onBudget?.invoke()
    }

    companion object {
        const val BUDGET = "/arc/budget"

        /** The watch face and the tile show the new sum. */
        fun refresh(context: Context) {
            ComplicationDataSourceUpdateRequester
                .create(context, ComponentName(context, BudgetComplication::class.java)).requestUpdateAll()
            TileService.getUpdater(context).requestUpdate(BudgetTile::class.java)
        }
    }
}

/** Gets the new sum also when the app of the watch is closed. */
class PhoneListener : WearableListenerService() {
    override fun onDataChanged(events: DataEventBuffer) {
        for (event in events) {
            if (event.type != DataEvent.TYPE_CHANGED || event.dataItem.uri.path != PhoneLink.BUDGET) continue
            Budget.save(this, DataMapItem.fromDataItem(event.dataItem).dataMap)
            PhoneLink.refresh(this)
        }
    }
}
