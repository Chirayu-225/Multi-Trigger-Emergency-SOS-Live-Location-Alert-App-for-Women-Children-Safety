package com.foxhound.safety

import android.app.PendingIntent
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import android.util.Log

/**
 * "SOS" tile in the Quick Settings pull-down. Reachable from the lock screen
 * without unlocking or finding the app.
 *
 * - App process alive (normal case with background protection): forwards the
 *   tap straight to Dart through [listener] -> SOS fires immediately.
 * - App not running: launches MainActivity with fh_action=sos; Dart picks it
 *   up via "takeLaunchAction" on start-up and fires the SOS.
 */
class SosTileService : TileService() {

    companion object {
        private const val TAG = "FoxHoundTile"

        /** Installed by MainActivity while the Flutter engine is alive. */
        @Volatile var listener: (() -> Unit)? = null
    }

    private val handler = Handler(Looper.getMainLooper())

    override fun onStartListening() {
        super.onStartListening()
        render("SOS", "Fox-Hound", Tile.STATE_ACTIVE)
    }

    override fun onClick() {
        super.onClick()
        val l = listener
        if (l != null) {
            l.invoke()
            render("SOS sent", "Contacts alerted", Tile.STATE_ACTIVE)
            handler.postDelayed({ render("SOS", "Fox-Hound", Tile.STATE_ACTIVE) }, 5000L)
            return
        }
        // Cold start: open the app with the SOS action.
        val intent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(MainActivity.EXTRA_ACTION, "sos")
        }
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                val pi = PendingIntent.getActivity(
                    this, 21, intent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
                startActivityAndCollapse(pi)
            } else {
                @Suppress("DEPRECATION")
                startActivityAndCollapse(intent)
            }
        } catch (e: Exception) {
            Log.e(TAG, "Could not launch app from tile", e)
        }
    }

    private fun render(label: String, subtitle: String, state: Int) {
        val tile = qsTile ?: return
        tile.label = label
        tile.state = state
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) tile.subtitle = subtitle
        tile.updateTile()
    }
}
