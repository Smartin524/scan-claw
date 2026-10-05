package com.saomaxia.saomaxia

import android.app.PendingIntent
import android.content.Intent
import android.os.Build
import android.provider.Settings
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import android.widget.Toast

/** Scans QR codes on the current screen from the user's Quick Settings panel. */
class ScreenScanTileService : TileService() {
    override fun onStartListening() {
        super.onStartListening()
        qsTile?.apply {
            state = Tile.STATE_INACTIVE
            label = getString(R.string.screen_scan_label)
            contentDescription = getString(R.string.screen_scan_description)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                subtitle = if (ScreenScanService.instance == null) {
                    getString(R.string.screen_scan_needs_setup)
                } else {
                    null
                }
            }
            updateTile()
        }
    }

    override fun onClick() {
        super.onClick()

        val service = ScreenScanService.instance
        if (service != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            service.scanScreen()
            return
        }

        Toast.makeText(this, R.string.screen_scan_enable_hint, Toast.LENGTH_LONG).show()
        val settingsIntent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startActivityAndCollapse(
                PendingIntent.getActivity(
                    this,
                    SETTINGS_REQUEST_CODE,
                    settingsIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                ),
            )
        } else {
            @Suppress("DEPRECATION")
            startActivityAndCollapse(settingsIntent)
        }
    }

    private companion object {
        const val SETTINGS_REQUEST_CODE = 1002
    }
}
