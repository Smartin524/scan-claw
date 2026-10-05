package com.saomaxia.saomaxia

import android.accessibilityservice.AccessibilityService
import android.content.Intent
import android.graphics.Bitmap
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.Display
import android.view.accessibility.AccessibilityEvent
import android.widget.Toast
import androidx.annotation.RequiresApi
import java.io.File

/**
 * Captures the current screen in memory and hands it to the scanner.
 * The capture lives only in the app cache and is deleted after scanning, so
 * nothing is written to the gallery.
 */
class ScreenScanService : AccessibilityService() {
    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
    }

    override fun onUnbind(intent: Intent?): Boolean {
        instance = null
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        instance = null
        super.onDestroy()
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) = Unit

    override fun onInterrupt() = Unit

    @RequiresApi(Build.VERSION_CODES.R)
    fun scanScreen() {
        // Close the Quick Settings panel first so it is not part of the capture.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            performGlobalAction(GLOBAL_ACTION_DISMISS_NOTIFICATION_SHADE)
        }
        Handler(Looper.getMainLooper()).postDelayed(::captureScreen, SHADE_CLOSE_DELAY_MS)
    }

    @RequiresApi(Build.VERSION_CODES.R)
    private fun captureScreen() {
        takeScreenshot(
            Display.DEFAULT_DISPLAY,
            mainExecutor,
            object : TakeScreenshotCallback {
                override fun onSuccess(screenshot: ScreenshotResult) {
                    val path = try {
                        saveScreenshot(screenshot)
                    } catch (_: Exception) {
                        null
                    }
                    if (path == null) {
                        showCaptureFailed()
                        return
                    }

                    startActivity(
                        Intent(this@ScreenScanService, MainActivity::class.java)
                            .setAction(ACTION_SCAN_SCREEN)
                            .putExtra(EXTRA_IMAGE_PATH, path)
                            .addFlags(
                                Intent.FLAG_ACTIVITY_NEW_TASK or
                                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                                    Intent.FLAG_ACTIVITY_SINGLE_TOP,
                            ),
                    )
                }

                override fun onFailure(errorCode: Int) = showCaptureFailed()
            },
        )
    }

    @RequiresApi(Build.VERSION_CODES.R)
    private fun saveScreenshot(screenshot: ScreenshotResult): String {
        val buffer = screenshot.hardwareBuffer
        val software = try {
            val hardware = Bitmap.wrapHardwareBuffer(buffer, screenshot.colorSpace)
                ?: error("Unable to read screenshot")
            hardware.copy(Bitmap.Config.ARGB_8888, false).also { hardware.recycle() }
        } finally {
            buffer.close()
        }

        // Keep at most one pending capture; MainActivity moves it out when scanning.
        val directory = File(cacheDir, CAPTURE_DIRECTORY).apply {
            mkdirs()
            listFiles()?.forEach(File::delete)
        }
        val file = File.createTempFile("screen_", ".jpg", directory)
        try {
            file.outputStream().use { software.compress(Bitmap.CompressFormat.JPEG, 95, it) }
        } finally {
            software.recycle()
        }
        return file.absolutePath
    }

    private fun showCaptureFailed() {
        Toast.makeText(this, R.string.screen_scan_capture_failed, Toast.LENGTH_SHORT).show()
    }

    companion object {
        const val ACTION_SCAN_SCREEN = "com.saomaxia.saomaxia.action.SCAN_SCREEN"
        const val EXTRA_IMAGE_PATH = "imagePath"
        const val CAPTURE_DIRECTORY = "screen_captures"
        private const val SHADE_CLOSE_DELAY_MS = 450L

        /** The connected service, or null while it is disabled in accessibility settings. */
        var instance: ScreenScanService? = null
            private set
    }
}
