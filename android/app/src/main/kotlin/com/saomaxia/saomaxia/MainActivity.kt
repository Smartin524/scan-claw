package com.saomaxia.saomaxia

import android.content.Intent
import android.net.Uri
import android.net.wifi.WifiNetworkSuggestion
import android.os.Build
import android.provider.Settings
import android.webkit.MimeTypeMap
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private var sharedImageChannel: MethodChannel? = null
    private var pendingSharedImage: Map<String, Any>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        clearAbandonedSharedImages()
        pendingSharedImage = sharedImageMessage(intent)
        sharedImageChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SHARED_IMAGE_CHANNEL,
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "takeInitialSharedImage" -> {
                        result.success(pendingSharedImage)
                        pendingSharedImage = null
                    }
                    "releaseSharedImage" -> {
                        val path = call.argument<String>("path")
                        result.success(path != null && deleteImportedImage(path))
                    }
                    else -> result.notImplemented()
                }
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            APP_TASK_CHANNEL,
        ).setMethodCallHandler { call, result ->
            if (call.method == "finishActivity") {
                result.success(null)
                // The launched target can share this task. Removing the whole task would
                // also close that target, so finish only the scanner activity itself.
                finish()
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            WIFI_CHANNEL,
        ).setMethodCallHandler { call, result ->
            if (call.method == "addNetwork") {
                result.success(
                    addWifiNetwork(
                        ssid = call.argument<String>("ssid") ?: "",
                        password = call.argument<String>("password") ?: "",
                        security = call.argument<String>("security") ?: "",
                        hidden = call.argument<Boolean>("hidden") ?: false,
                    ),
                )
            } else {
                result.notImplemented()
            }
        }
    }

    /// Opens the system "save network" dialog (Android 11+). Returns false when the
    /// network cannot be offered this way, so the caller falls back to Wi-Fi settings.
    private fun addWifiNetwork(ssid: String, password: String, security: String, hidden: Boolean): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R || ssid.isEmpty()) return false

        return try {
            val builder = WifiNetworkSuggestion.Builder()
                .setSsid(ssid)
                .setIsHiddenSsid(hidden)
            when {
                security == "WEP" -> return false
                security == "SAE" || security == "WPA3" -> builder.setWpa3Passphrase(password)
                password.isNotEmpty() && security != "NOPASS" -> builder.setWpa2Passphrase(password)
            }
            val intent = Intent(Settings.ACTION_WIFI_ADD_NETWORKS).putParcelableArrayListExtra(
                Settings.EXTRA_WIFI_NETWORK_LIST,
                arrayListOf(builder.build()),
            )
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)

        val message = sharedImageMessage(intent) ?: return
        val channel = sharedImageChannel
        if (channel == null) {
            pendingSharedImage = message
        } else {
            channel.invokeMethod("sharedImage", message)
        }
    }

    /// Imports a shared image or screen capture and describes it for the Dart side.
    private fun sharedImageMessage(intent: Intent?): Map<String, Any>? {
        val path = importSharedImage(intent) ?: return null
        return mapOf(
            "path" to path,
            "fromScreen" to (intent?.action == ScreenScanService.ACTION_SCAN_SCREEN),
        )
    }

    private fun importSharedImage(intent: Intent?): String? {
        if (intent?.action == ScreenScanService.ACTION_SCAN_SCREEN) {
            return importScreenCapture(intent)
        }
        if (intent?.action != Intent.ACTION_SEND || intent.type?.startsWith("image/") != true) {
            return null
        }

        val uri = sharedImageUri(intent) ?: return null
        val sharedImagesDirectory = File(cacheDir, SHARED_IMAGES_DIRECTORY).apply { mkdirs() }
        val extension = MimeTypeMap.getSingleton()
            .getExtensionFromMimeType(intent.type)
            ?.takeIf { it.matches(Regex("[a-zA-Z0-9]{1,8}")) }
            ?: "img"
        val destination = File.createTempFile("shared_qr_", ".$extension", sharedImagesDirectory)

        return try {
            val input = contentResolver.openInputStream(uri)
            if (input == null) {
                destination.delete()
                return null
            }
            input.use { source ->
                destination.outputStream().use(source::copyTo)
            }
            destination.absolutePath
        } catch (_: Exception) {
            destination.delete()
            null
        }
    }

    /// Moves a capture from [ScreenScanService] into the shared image directory, so the
    /// regular shared-image flow scans it and deletes it afterwards. Only files inside the
    /// app's own capture directory are accepted.
    private fun importScreenCapture(intent: Intent): String? {
        val path = intent.getStringExtra(ScreenScanService.EXTRA_IMAGE_PATH) ?: return null
        val capture = File(path)
        val captureDirectory = File(cacheDir, ScreenScanService.CAPTURE_DIRECTORY)
        if (capture.parentFile?.canonicalFile != captureDirectory.canonicalFile || !capture.isFile) {
            return null
        }

        val sharedImagesDirectory = File(cacheDir, SHARED_IMAGES_DIRECTORY).apply { mkdirs() }
        val destination = File(sharedImagesDirectory, capture.name)
        return if (capture.renameTo(destination)) destination.absolutePath else null
    }

    @Suppress("DEPRECATION")
    private fun sharedImageUri(intent: Intent): Uri? {
        return if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            intent.getParcelableExtra(Intent.EXTRA_STREAM)
        } ?: intent.clipData?.getItemAt(0)?.uri
    }

    private fun deleteImportedImage(path: String): Boolean {
        val sharedImagesDirectory = File(cacheDir, SHARED_IMAGES_DIRECTORY)
        val file = File(path)
        if (file.parentFile?.canonicalFile != sharedImagesDirectory.canonicalFile) return false
        return !file.exists() || file.delete()
    }

    private fun clearAbandonedSharedImages() {
        File(cacheDir, SHARED_IMAGES_DIRECTORY).listFiles()?.forEach(File::delete)
    }

    private companion object {
        const val SHARED_IMAGE_CHANNEL = "com.saomaxia.saomaxia/shared_image"
        const val APP_TASK_CHANNEL = "com.saomaxia.saomaxia/app_task"
        const val WIFI_CHANNEL = "com.saomaxia.saomaxia/wifi"
        const val SHARED_IMAGES_DIRECTORY = "shared_images"
    }
}
