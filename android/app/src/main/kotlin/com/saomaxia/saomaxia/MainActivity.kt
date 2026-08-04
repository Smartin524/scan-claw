package com.saomaxia.saomaxia

import android.content.Intent
import android.net.Uri
import android.webkit.MimeTypeMap
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private var sharedImageChannel: MethodChannel? = null
    private var pendingSharedImagePath: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        clearAbandonedSharedImages()
        pendingSharedImagePath = importSharedImage(intent)
        sharedImageChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SHARED_IMAGE_CHANNEL,
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "takeInitialSharedImage" -> {
                        result.success(pendingSharedImagePath)
                        pendingSharedImagePath = null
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
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)

        val importedPath = importSharedImage(intent) ?: return
        val channel = sharedImageChannel
        if (channel == null) {
            pendingSharedImagePath = importedPath
        } else {
            channel.invokeMethod("sharedImage", importedPath)
        }
    }

    private fun importSharedImage(intent: Intent?): String? {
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
        const val SHARED_IMAGES_DIRECTORY = "shared_images"
    }
}
