package app.shelf.reader

import android.Manifest
import android.content.ContentValues
import android.content.pm.PackageManager
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel
import java.io.File

private const val GALLERY_CHANNEL = "app.shelf/gallery"
private const val WIDGET_CHANNEL = "app.shelf/widget"
private const val WRITE_STORAGE_REQUEST = 1701

class MainActivity : FlutterActivity() {
    private var pendingGalleryBytes: ByteArray? = null
    private var pendingGalleryFileName: String? = null
    private var pendingGalleryResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, UPDATER_CHANNEL)
            .setMethodCallHandler(Updater(this))
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, GALLERY_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method != "saveImage") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val bytes = call.argument<ByteArray>("bytes")
                val fileName = call.argument<String>("fileName")
                if (bytes == null || fileName.isNullOrBlank()) {
                    result.error("invalid_image", "Image data is missing.", null)
                    return@setMethodCallHandler
                }
                saveImage(bytes, fileName, result)
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WIDGET_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method != "update") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val data = call.arguments as? Map<*, *>
                if (data == null) {
                    result.error("invalid_widget_data", "Widget data is missing.", null)
                    return@setMethodCallHandler
                }
                ShelfWidgetProvider.save(
                    applicationContext,
                    data.entries.associate { (key, value) -> key.toString() to value }
                )
                result.success(null)
            }
    }

    private fun saveImage(
        bytes: ByteArray,
        fileName: String,
        result: MethodChannel.Result
    ) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            try {
                val values = ContentValues().apply {
                    put(MediaStore.Images.Media.DISPLAY_NAME, fileName)
                    put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                    put(
                        MediaStore.Images.Media.RELATIVE_PATH,
                        "${Environment.DIRECTORY_PICTURES}/Shelf"
                    )
                    put(MediaStore.Images.Media.IS_PENDING, 1)
                }
                val uri = contentResolver.insert(
                    MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                    values
                ) ?: throw IllegalStateException("Gallery did not accept the image.")
                try {
                    contentResolver.openOutputStream(uri)?.use { it.write(bytes) }
                        ?: throw IllegalStateException("Could not write the image.")
                    val ready = ContentValues().apply {
                        put(MediaStore.Images.Media.IS_PENDING, 0)
                    }
                    contentResolver.update(uri, ready, null, null)
                    result.success(uri.toString())
                } catch (error: Exception) {
                    contentResolver.delete(uri, null, null)
                    throw error
                }
            } catch (error: Exception) {
                result.error("gallery_save_failed", error.message, null)
            }
            return
        }

        if (checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            pendingGalleryBytes = bytes
            pendingGalleryFileName = fileName
            pendingGalleryResult = result
            requestPermissions(
                arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE),
                WRITE_STORAGE_REQUEST
            )
            return
        }
        writeLegacyImage(bytes, fileName, result)
    }

    private fun writeLegacyImage(
        bytes: ByteArray,
        fileName: String,
        result: MethodChannel.Result
    ) {
        try {
            val directory = File(
                Environment.getExternalStoragePublicDirectory(
                    Environment.DIRECTORY_PICTURES
                ),
                "Shelf"
            )
            if (!directory.exists() && !directory.mkdirs()) {
                throw IllegalStateException("Could not create the Gallery folder.")
            }
            val image = File(directory, fileName)
            image.writeBytes(bytes)
            MediaScannerConnection.scanFile(
                this,
                arrayOf(image.absolutePath),
                arrayOf("image/png"),
                null
            )
            result.success(Uri.fromFile(image).toString())
        } catch (error: Exception) {
            result.error("gallery_save_failed", error.message, null)
        }
    }

    @Deprecated("Deprecated in Android")
    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != WRITE_STORAGE_REQUEST) return
        val result = pendingGalleryResult ?: return
        val bytes = pendingGalleryBytes
        val fileName = pendingGalleryFileName
        pendingGalleryResult = null
        pendingGalleryBytes = null
        pendingGalleryFileName = null
        if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED &&
            bytes != null && fileName != null
        ) {
            writeLegacyImage(bytes, fileName, result)
        } else {
            result.error("gallery_permission_denied", "Gallery permission was denied.", null)
        }
    }
}