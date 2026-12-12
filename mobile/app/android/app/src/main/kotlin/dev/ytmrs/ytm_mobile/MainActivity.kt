package dev.ytmrs.ytm_mobile

// AudioServiceActivity lets audio_service share this activity's FlutterEngine.
// A plain FlutterActivity would make the service spawn a second engine and run
// main() again, which used to duplicate the Rust worker.
import com.ryanheise.audioservice.AudioServiceActivity
import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    private val pickAudio = 4821
    private var pending: MethodChannel.Result? = null
    private var channel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dev.ytmrs/audio_documents")
        channel?.setMethodCallHandler { call, result ->
            when {
                call.method != "open" -> result.notImplemented()
                pending != null -> result.error("busy", "Picker already open", null)
                else -> {
                    pending = result
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "audio/*"
                        putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                    }
                    try {
                        startActivityForResult(intent, pickAudio)
                    } catch (e: android.content.ActivityNotFoundException) {
                        pending = null
                        result.error("unavailable", null, null)
                    }
                }
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != pickAudio) return
        val result = pending ?: return
        pending = null
        if (resultCode != Activity.RESULT_OK || data == null) {
            result.success(emptyList<Map<String, String>>())
            return
        }
        val documents = linkedSetOf<Uri>()
        data.data?.let(documents::add)
        data.clipData?.let { clip ->
            for (index in 0 until clip.itemCount) clip.getItemAt(index).uri?.let(documents::add)
        }
        try {
            // Return metadata only. ExoPlayer streams each granted URI via ContentResolver.
            val selected = documents.filter { it.scheme == "content" }.map { uri ->
                if (data.flags and Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION != 0) {
                    try {
                        contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    } catch (_: SecurityException) {
                        // The temporary read grant still permits this playback session.
                    }
                }
                val name = contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
                    if (it.moveToFirst()) it.getString(0) else null
                }
                mapOf("uri" to uri.toString(), "name" to (name ?: uri.lastPathSegment.orEmpty()))
            }
            result.success(selected)
        } catch (e: RuntimeException) {
            result.error("document_unavailable", null, null)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channel?.setMethodCallHandler(null)
        pending?.error("activity_closed", null, null)
        pending = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
