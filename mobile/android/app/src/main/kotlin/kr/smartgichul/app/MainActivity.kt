package kr.smartgichul.app

import android.app.Activity
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val papers by lazy { File(noBackupFilesDir, "hann").apply { mkdirs() } }
    private val worker = Executors.newSingleThreadExecutor()
    private var pending: Pick? = null
    private data class Pick(val sha: String, val size: Int, val images: Boolean, val batch: Map<String, Int>?, val reply: MethodChannel.Result)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kr.smartgichul.app/hann")
            .setMethodCallHandler { call, reply ->
                if (call.method == "directory") {
                    reply.success(papers.absolutePath)
                    return@setMethodCallHandler
                }
                val sha = call.argument<String>("sha")
                if (sha == null || !sha.matches(Regex("[a-f0-9]{64}"))) {
                    reply.error("invalid", "Unknown paper", null)
                    return@setMethodCallHandler
                }
                when (call.method) {
                    "verify" -> background(reply) {
                        val file = File(papers, "$sha.pdf")
                        val digest = MessageDigest.getInstance("SHA-256")
                        file.inputStream().use { input ->
                            val buffer = ByteArray(65536)
                            while (true) {
                                val count = input.read(buffer)
                                if (count < 0) break
                                digest.update(buffer, 0, count)
                            }
                        }
                        digest.digest().joinToString("") { "%02x".format(it) } == sha
                    }
                    "render" -> {
                        val region = call.argument<List<Int>>("region").orEmpty()
                        background(reply) { render(File(papers, "$sha.pdf"), region) }
                    }
                    "pick", "pickImages", "pickPdfs" -> {
                        val images = call.method == "pickImages"
                        val batch = if (call.method == "pickPdfs") {
                            call.argument<Map<String, Int>>("papers").orEmpty()
                        } else null
                        val size = call.argument<Int>("bytes") ?: 0
                        if (pending != null || size !in 1..64000000 ||
                            (batch != null && (batch.size !in 1..37 || batch.values.maxOrNull() != size))) {
                            reply.error("busy", "Cannot select file", null)
                        } else {
                            pending = Pick(sha, size, images, batch, reply)
                            try {
                                startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                    type = if (images) "image/jpeg" else "application/pdf"
                                    if (images || batch != null) putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                                    addCategory(Intent.CATEGORY_OPENABLE)
                                }, PICK_PDF)
                            } catch (_: Exception) {
                                pending = null
                                reply.error("picker", "No document picker", null)
                            }
                        }
                    }
                    else -> reply.notImplemented()
                }
            }
    }

    private fun background(reply: MethodChannel.Result, work: () -> Any) {
        worker.execute {
            try {
                val output = work()
                runOnUiThread { reply.success(output) }
            } catch (_: Exception) {
                runOnUiThread { reply.error("pdf", "Cannot read paper", null) }
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != PICK_PDF) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val pick = pending ?: return
        pending = null
        if (resultCode != Activity.RESULT_OK || data == null) {
            pick.reply.success(false)
            return
        }
        background(pick.reply) {
            if (pick.batch != null) {
                val clip = data.clipData
                val count = clip?.itemCount ?: 1
                require(count in 1..37)
                val accepted = mutableSetOf<String>()
                return@background List(count) { index ->
                    val uri = if (clip == null) data.data else clip.getItemAt(index).uri
                    try {
                        require(uri != null && uri.scheme == "content")
                        requireNotNull(contentResolver.openInputStream(uri)).use { input ->
                            stagePdf(input, papers, pick.batch, accepted)
                        }
                    } catch (_: Exception) {
                        ""
                    }
                }
            }
            if (pick.images) {
                val clip = data.clipData
                val count = clip?.itemCount ?: 1
                require(count in 1..50 && pick.size <= 5_000_000)
                var remaining = 5_000_000
                val buffer = ByteArray(65536)
                return@background List(count) { index ->
                    val image = if (clip == null) data.data else clip.getItemAt(index).uri
                    require(image != null && image.scheme == "content")
                    val output = ByteArrayOutputStream()
                    requireNotNull(contentResolver.openInputStream(image)).use { input ->
                        while (true) {
                            val count = input.read(buffer)
                            if (count < 0) break
                            remaining -= count
                            require(remaining >= 0)
                            output.write(buffer, 0, count)
                        }
                    }
                    output.toByteArray()
                }
            }
            val uri = requireNotNull(data.data)
            require(uri.scheme == "content")
            requireNotNull(contentResolver.openInputStream(uri)).use { input ->
                File(papers, "${pick.sha}.part").outputStream().use { output ->
                    val buffer = ByteArray(65536)
                    var total = 0
                    while (true) {
                        val read = input.read(buffer)
                        if (read < 0) break
                        total += read
                        require(total <= pick.size)
                        output.write(buffer, 0, read)
                    }
                }
            }
            true
        }
    }

    private fun render(file: File, region: List<Int>): ByteArray {
        require(region.size == 5)
        val (pageNumber, left, top, right, bottom) = region
        require(left in 0 until right && right <= 1456 && top in 0 until bottom && bottom <= 2064)
        val width = 1152
        val height = (width * (bottom - top) / (right - left)).coerceIn(1, 3600)
        // PdfRenderer owns the descriptor after successful construction.
        val fd = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
        val renderer = try { PdfRenderer(fd) } catch (e: Exception) { fd.close(); throw e }
        return renderer.use { document ->
            document.openPage(pageNumber - 1).use { page ->
                val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                try {
                    bitmap.eraseColor(Color.WHITE)
                    val sx = width.toFloat() / (right - left)
                    val sy = height.toFloat() / (bottom - top)
                    val matrix = Matrix().apply {
                        setScale(sx * 1456 / page.width, sy * 2064 / page.height)
                        postTranslate(-left * sx, -top * sy)
                    }
                    page.render(bitmap, null, matrix, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                    ByteArrayOutputStream().use { stream ->
                        check(bitmap.compress(Bitmap.CompressFormat.PNG, 100, stream))
                        stream.toByteArray()
                    }
                } finally {
                    bitmap.recycle()
                }
            }
        }
    }

    override fun onDestroy() {
        worker.shutdown()
        super.onDestroy()
    }

    companion object { private const val PICK_PDF = 0x48a1 }
}

// Only bytes matching the app's catalog reach a per-paper staging path.
// Never use the provider's filename or send the complete batch over the channel.
private fun stagePdf(
    input: java.io.InputStream,
    directory: File,
    expected: Map<String, Int>,
    accepted: MutableSet<String>
): String {
    val temp = File(directory, "selecting.part")
    try {
        val digest = MessageDigest.getInstance("SHA-256")
        val limit = requireNotNull(expected.values.maxOrNull())
        val buffer = ByteArray(65536)
        var size = 0
        temp.outputStream().use { output ->
            while (true) {
                val count = input.read(buffer)
                if (count < 0) break
                size += count
                require(size <= limit)
                digest.update(buffer, 0, count)
                output.write(buffer, 0, count)
            }
        }
        val sha = digest.digest().joinToString("") { "%02x".format(it) }
        if (expected[sha] != size || sha in accepted) return ""
        if (!temp.renameTo(File(directory, "$sha.batch"))) return ""
        accepted.add(sha)
        return sha
    } finally {
        temp.delete()
    }
}
