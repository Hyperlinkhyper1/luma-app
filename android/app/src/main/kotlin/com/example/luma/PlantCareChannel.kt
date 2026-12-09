package com.example.luma

import android.Manifest
import android.app.Activity
import android.content.ClipData
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ColorSpace
import android.graphics.ImageDecoder
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import androidx.core.content.FileProvider
import com.google.mlkit.vision.barcode.BarcodeScanning
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

class PlantCareFileProvider : FileProvider()

internal class PlantCareChannel(private val activity: Activity) {
    private var channel: MethodChannel? = null
    private var imageWorker: ExecutorService? = null
    private var pendingImage: MethodChannel.Result? = null
    private var persistPickedImage = false
    private var capture: File? = null
    private val captureDirectory get() = File(activity.cacheDir, "plant_care_camera")

    fun attach(messenger: BinaryMessenger) {
        imageWorker = Executors.newFixedThreadPool(2)
        channel = MethodChannel(messenger, "luma/plant_care").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickImage" -> pickImage(call.arguments == true, result)
                    "captureImage" -> captureImage(result)
                    "discardCapture" -> {
                        val file = (call.arguments as? String)?.let(::File)
                        if (file != null && file.parentFile == captureDirectory) file.delete()
                        result.success(null)
                    }
                    "scanBarcode" -> withImage(call.arguments, result) { image ->
                        val scanner = BarcodeScanning.getClient()
                        scanner.process(image).addOnCompleteListener { task ->
                            scanner.close()
                            if (task.isSuccessful) {
                                val barcode = task.result.firstOrNull { !it.rawValue.isNullOrBlank() }
                                result.success(barcode?.let {
                                    mapOf("value" to it.rawValue, "format" to it.format)
                                })
                            } else {
                                result.error("barcode_failed", null, null)
                            }
                        }
                    }
                    "readText" -> withImage(call.arguments, result) { image ->
                        val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
                        recognizer.process(image).addOnCompleteListener { task ->
                            recognizer.close()
                            if (task.isSuccessful) {
                                result.success(task.result.text)
                            } else {
                                result.error("text_failed", null, null)
                            }
                        }
                    }
                    "readThumbnail" -> {
                        runInBackground(result) {
                            val reference = call.arguments as? String
                            result.success(reference?.let { thumbnail(referenceUri(it)) })
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    fun detach() {
        channel?.setMethodCallHandler(null)
        channel = null
        imageWorker?.shutdown()
        imageWorker = null
        pendingImage = null
        capture?.delete()
        capture = null
    }

    private fun beginImageRequest(result: MethodChannel.Result): Boolean {
        if (pendingImage != null) {
            result.error("image_picker_busy", null, null)
            return false
        }
        pendingImage = result
        return true
    }

    @Suppress("DEPRECATION")
    private fun pickImage(persistAccess: Boolean, result: MethodChannel.Result) {
        if (!beginImageRequest(result)) return
        persistPickedImage = persistAccess
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "image/*"
            putExtra(Intent.EXTRA_LOCAL_ONLY, true)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        try {
            activity.startActivityForResult(intent, PICK_IMAGE_REQUEST)
        } catch (_: Exception) {
            failImageRequest()
        }
    }

    private fun captureImage(result: MethodChannel.Result) {
        if (!beginImageRequest(result)) return
        if (activity.checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) {
            openCamera()
        } else {
            activity.requestPermissions(arrayOf(Manifest.permission.CAMERA), CAMERA_PERMISSION_REQUEST)
        }
    }

    fun onRequestPermissionsResult(code: Int, grants: IntArray): Boolean {
        if (code != CAMERA_PERMISSION_REQUEST) return false
        if (pendingImage != null) {
            if (grants.firstOrNull() == PackageManager.PERMISSION_GRANTED) openCamera()
            else failImageRequest()
        }
        return true
    }

    @Suppress("DEPRECATION")
    private fun openCamera() {
        try {
            captureDirectory.mkdirs()
            val output = File.createTempFile("label_", ".jpg", captureDirectory)
            capture = output
            val uri = FileProvider.getUriForFile(
                activity,
                "${activity.packageName}.plant_care",
                output,
            )
            val camera = Intent(MediaStore.ACTION_IMAGE_CAPTURE).apply {
                putExtra(MediaStore.EXTRA_OUTPUT, uri)
                clipData = ClipData.newRawUri("label", uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
            }
            activity.startActivityForResult(camera, CAPTURE_IMAGE_REQUEST)
        } catch (_: Exception) {
            failImageRequest()
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != PICK_IMAGE_REQUEST && requestCode != CAPTURE_IMAGE_REQUEST) return
        val result = pendingImage ?: return
        pendingImage = null
        if (requestCode == CAPTURE_IMAGE_REQUEST) {
            val output = capture
            capture = null
            if (resultCode == Activity.RESULT_OK && output != null && output.length() > 0) {
                result.success(output.path)
            } else {
                output?.delete()
                result.success(null)
            }
            return
        }

        val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
        try {
            if (uri != null && persistPickedImage) {
                activity.contentResolver.takePersistableUriPermission(
                    uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION,
                )
            }
            result.success(uri?.toString())
        } catch (_: SecurityException) {
            result.error("photo_access_failed", null, null)
        }
    }

    private fun failImageRequest() {
        capture?.delete()
        capture = null
        pendingImage?.error("image_picker_failed", null, null)
        pendingImage = null
    }

    private fun referenceUri(reference: String): Uri =
        if (reference.startsWith("content://")) Uri.parse(reference) else Uri.fromFile(File(reference))

    private fun withImage(
        argument: Any?,
        result: MethodChannel.Result,
        operation: (InputImage) -> Unit,
    ) {
        val reference = argument as? String
        if (reference == null) {
            result.error("invalid_image", null, null)
            return
        }
        runInBackground(result) {
            val uri = referenceUri(reference)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                val bitmap = decodeSampledImage(uri, 4096)
                operation(InputImage.fromBitmap(bitmap, 0))
            } else {
                operation(InputImage.fromFilePath(activity, uri))
            }
        }
    }

    private fun runInBackground(result: MethodChannel.Result, operation: () -> Unit) {
        // Flutter method-channel results may be completed from any thread.
        imageWorker?.execute {
            try {
                operation()
            } catch (_: Exception) {
                result.error("image_read_failed", null, null)
            }
        } ?: result.error("image_worker_unavailable", null, null)
    }

    private fun thumbnail(uri: Uri): ByteArray? {
        val bitmap = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            decodeSampledImage(uri, 600)
        } else {
            legacyThumbnail(uri) ?: return null
        }
        return try {
            ByteArrayOutputStream().use {
                if (bitmap.compress(Bitmap.CompressFormat.JPEG, 85, it)) it.toByteArray() else null
            }
        } finally {
            bitmap.recycle()
        }
    }

    @android.annotation.TargetApi(Build.VERSION_CODES.P)
    private fun decodeSampledImage(uri: Uri, maxDimension: Int): Bitmap {
        val source = if (uri.scheme == "file") {
            ImageDecoder.createSource(File(requireNotNull(uri.path)))
        } else {
            ImageDecoder.createSource(activity.contentResolver, uri)
        }
        return ImageDecoder.decodeBitmap(source) { decoder, info, _ ->
            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            decoder.setTargetColorSpace(ColorSpace.get(ColorSpace.Named.SRGB))
            val width = info.size.width
            val height = info.size.height
            val dimension = maxOf(width, height)
            if (dimension > maxDimension) {
                val scale = maxDimension.toDouble() / dimension
                decoder.setTargetSize(
                    (width * scale).toInt().coerceAtLeast(1),
                    (height * scale).toInt().coerceAtLeast(1),
                )
            }
        }
    }

    private fun legacyThumbnail(uri: Uri): Bitmap? {
        val resolver = activity.contentResolver
        val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, options) }
        if (options.outWidth <= 0 || options.outHeight <= 0) return null
        options.inJustDecodeBounds = false
        options.inSampleSize = 1
        while (maxOf(options.outWidth, options.outHeight) / options.inSampleSize > 600) {
            options.inSampleSize *= 2
        }
        return resolver.openInputStream(uri)?.use {
            BitmapFactory.decodeStream(it, null, options)
        }
    }

    private companion object {
        const val PICK_IMAGE_REQUEST = 4714
        const val CAPTURE_IMAGE_REQUEST = 4715
        const val CAMERA_PERMISSION_REQUEST = 4716
    }
}
