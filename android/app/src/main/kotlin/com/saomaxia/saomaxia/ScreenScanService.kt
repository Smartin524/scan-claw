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
import com.huawei.hms.hmsscankit.ScanUtil
import com.huawei.hms.ml.scan.HmsScan
import com.huawei.hms.ml.scan.HmsScanFrame
import com.huawei.hms.ml.scan.HmsScanFrameOptions
import java.io.File
import java.util.concurrent.Executors

/**
 * Captures the current screen in memory and checks it for QR codes. Only when a code
 * is found is the capture handed to the scanner UI; otherwise the user stays where
 * they are. The capture lives only in the app cache and is deleted after scanning,
 * so nothing is written to the gallery.
 */
class ScreenScanService : AccessibilityService() {
    private val decodeExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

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
        decodeExecutor.shutdown()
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
        mainHandler.postDelayed({ captureScreen(attempt = 1) }, SHADE_CLOSE_DELAY_MS)
    }

    @RequiresApi(Build.VERSION_CODES.R)
    private fun captureScreen(attempt: Int) {
        takeScreenshot(
            Display.DEFAULT_DISPLAY,
            mainExecutor,
            object : TakeScreenshotCallback {
                override fun onSuccess(screenshot: ScreenshotResult) {
                    val bitmap = try {
                        softwareBitmap(screenshot)
                    } catch (_: Exception) {
                        null
                    }
                    if (bitmap == null) {
                        showToast(R.string.screen_scan_capture_failed)
                        return
                    }
                    decodeExecutor.execute { handleCapture(bitmap, attempt) }
                }

                override fun onFailure(errorCode: Int) {
                    showToast(
                        if (errorCode == ERROR_TAKE_SCREENSHOT_SECURE_WINDOW) {
                            R.string.screen_scan_secure_window
                        } else {
                            R.string.screen_scan_capture_failed
                        },
                    )
                }
            },
        )
    }

    @RequiresApi(Build.VERSION_CODES.R)
    private fun handleCapture(bitmap: Bitmap, attempt: Int) {
        try {
            when {
                containsCode(bitmap) -> {
                    val path = saveCapture(bitmap)
                    mainHandler.post { openScanner(path) }
                }
                isBlank(bitmap) -> showToast(R.string.screen_scan_secure_window)
                // The panel may still have been closing (ColorOS blurs the whole screen),
                // so try once more. Screenshots are rate-limited to one per second.
                attempt < MAX_ATTEMPTS -> mainHandler.postDelayed(
                    { captureScreen(attempt + 1) },
                    RETRY_DELAY_MS,
                )
                else -> showToast(R.string.screen_scan_no_code)
            }
        } catch (_: Exception) {
            showToast(R.string.screen_scan_capture_failed)
        } finally {
            bitmap.recycle()
        }
    }

    private fun containsCode(bitmap: Bitmap): Boolean {
        fun decode(multiMode: Boolean): Boolean {
            val options = HmsScanFrameOptions.Creator()
                .setHmsScanTypes(HmsScan.QRCODE_SCAN_TYPE)
                .setMultiMode(multiMode)
                .setPhotoMode(true)
                .setParseResult(false)
                .create()
            return ScanUtil.decode(this, HmsScanFrame(bitmap), options)
                ?.hmsScans.orEmpty()
                .any { scan -> !scan.originalValue.isNullOrEmpty() }
        }
        return decode(multiMode = true) || decode(multiMode = false)
    }

    /// Secure windows (such as payment code pages) are captured as solid black.
    private fun isBlank(bitmap: Bitmap): Boolean {
        val samples = 12
        for (x in 0 until samples) {
            for (y in 0 until samples) {
                val pixel = bitmap.getPixel(
                    bitmap.width * (2 * x + 1) / (2 * samples),
                    bitmap.height * (2 * y + 1) / (2 * samples),
                )
                if ((pixel shr 16 and 0xFF) + (pixel shr 8 and 0xFF) + (pixel and 0xFF) > 24) {
                    return false
                }
            }
        }
        return true
    }

    @RequiresApi(Build.VERSION_CODES.R)
    private fun softwareBitmap(screenshot: ScreenshotResult): Bitmap {
        val buffer = screenshot.hardwareBuffer
        try {
            val hardware = Bitmap.wrapHardwareBuffer(buffer, screenshot.colorSpace)
                ?: error("Unable to read screenshot")
            return hardware.copy(Bitmap.Config.ARGB_8888, false).also { hardware.recycle() }
        } finally {
            buffer.close()
        }
    }

    private fun saveCapture(bitmap: Bitmap): String {
        // Keep at most one pending capture; MainActivity moves it out when scanning.
        val directory = File(cacheDir, CAPTURE_DIRECTORY).apply {
            mkdirs()
            listFiles()?.forEach(File::delete)
        }
        val file = File.createTempFile("screen_", ".jpg", directory)
        file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.JPEG, 95, it) }
        return file.absolutePath
    }

    private fun openScanner(path: String) {
        startActivity(
            Intent(this, MainActivity::class.java)
                .setAction(ACTION_SCAN_SCREEN)
                .putExtra(EXTRA_IMAGE_PATH, path)
                .addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP,
                ),
        )
    }

    private fun showToast(message: Int) {
        mainHandler.post { Toast.makeText(this, message, Toast.LENGTH_SHORT).show() }
    }

    companion object {
        const val ACTION_SCAN_SCREEN = "com.saomaxia.saomaxia.action.SCAN_SCREEN"
        const val EXTRA_IMAGE_PATH = "imagePath"
        const val CAPTURE_DIRECTORY = "screen_captures"
        private const val SHADE_CLOSE_DELAY_MS = 450L
        private const val RETRY_DELAY_MS = 1000L
        private const val MAX_ATTEMPTS = 2

        /** The connected service, or null while it is disabled in accessibility settings. */
        var instance: ScreenScanService? = null
            private set
    }
}
