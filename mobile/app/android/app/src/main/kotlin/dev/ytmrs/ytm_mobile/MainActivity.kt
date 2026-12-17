package dev.ytmrs.ytm_mobile

// AudioServiceActivity lets audio_service share this activity's FlutterEngine.
// A plain FlutterActivity would make the service spawn a second engine and run
// main() again, which used to duplicate the Rust worker.
import com.ryanheise.audioservice.AudioServiceActivity
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.content.pm.Signature
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest

class MainActivity : AudioServiceActivity() {
    private val pickAudio = 4821
    private var pending: MethodChannel.Result? = null
    private var channel: MethodChannel? = null
    private var updaterChannel: MethodChannel? = null
    private var linksChannel: MethodChannel? = null
    private var pendingOAuthLink: String? = null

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

        updaterChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dev.ytmrs/updater")
        updaterChannel?.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "appInfo" -> result.success(appInfo())
                    "isWifiConnected" -> result.success(isWifiConnected())
                    "canInstallPackages" -> result.success(canInstallPackages())
                    "openInstallPermissionSettings" -> {
                        openInstallPermissionSettings()
                        result.success(null)
                    }
                    "verifyApk" -> {
                        val path = call.argument<String>("path")
                            ?: throw IllegalArgumentException("missing path")
                        val expectedPackage = call.argument<String>("expectedPackageId")
                            ?: throw IllegalArgumentException("missing expectedPackageId")
                        val minVersion = call.argument<Number>("minVersionCode")?.toLong()
                            ?: throw IllegalArgumentException("missing minVersionCode")
                        val expectedSigner = call.argument<String>("expectedSignerSha256")
                            ?: throw IllegalArgumentException("missing expectedSignerSha256")
                        result.success(verifyApk(path, expectedPackage, minVersion, expectedSigner))
                    }
                    "installApk" -> {
                        val path = call.argument<String>("path")
                            ?: throw IllegalArgumentException("missing path")
                        result.success(installApk(path))
                    }
                    else -> result.notImplemented()
                }
            } catch (e: SecurityException) {
                result.error("updater_security", e.message, null)
            } catch (e: Exception) {
                result.error("updater_error", e.message, null)
            }
        }

        // OAuth redirects arrive as sonelix://oauth/... VIEW intents. Buffer a
        // cold-start link until Dart asks for it, and forward warm links.
        val launchData = intent?.data
        if (launchData != null && launchData.scheme == "sonelix") {
            pendingOAuthLink = launchData.toString()
        }
        linksChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dev.ytmrs/oauth_links")
        linksChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialLink" -> {
                    result.success(pendingOAuthLink)
                    pendingOAuthLink = null
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val data = intent.data ?: return
        if (data.scheme != "sonelix") return
        val target = linksChannel
        if (target != null) {
            target.invokeMethod("onLink", data.toString())
        } else {
            pendingOAuthLink = data.toString()
        }
    }

    private fun appInfo(): Map<String, Any> {
        val info = packageInfoFor(packageName)
        return mapOf(
            "packageId" to packageName,
            "versionName" to (info.versionName ?: ""),
            "versionCode" to versionCode(info),
            "signerSha256" to (signerSha256(info) ?: ""),
        )
    }

    private fun isWifiConnected(): Boolean {
        val connectivity = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val network = connectivity.activeNetwork ?: return false
        val capabilities = connectivity.getNetworkCapabilities(network) ?: return false
        return capabilities.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) ||
            capabilities.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET)
    }

    private fun canInstallPackages(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            packageManager.canRequestPackageInstalls()
        } else {
            true
        }
    }

    private fun openInstallPermissionSettings() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val settings = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:$packageName"),
            )
            startActivity(settings)
        }
    }

    private fun verifyApk(
        path: String,
        expectedPackage: String,
        minVersion: Long,
        expectedSigner: String,
    ): Map<String, Any?> {
        val file = File(path)
        if (!file.isFile) return invalidApk("Downloaded file is missing.")
        val canonical = file.canonicalFile
        if (!isInCache(canonical)) {
            return invalidApk("Downloaded file is outside the app cache.")
        }
        val info = archiveInfo(canonical) ?: return invalidApk("Could not parse the APK.")
        val packageId = info.packageName
        val code = versionCode(info)
        val signer = signerSha256(info) ?: ""
        val expected = expectedSigner.trim().lowercase()
        val reason = when {
            packageId != expectedPackage -> "Package ID mismatch."
            code < minVersion -> "Version code is not newer than the installed app."
            signer.isEmpty() || expected.isEmpty() -> "APK signing certificate is missing."
            signer != expected -> "APK signing certificate does not match the installed Sonelix signer."
            else -> null
        }
        return mapOf(
            "valid" to (reason == null),
            "packageId" to packageId,
            "versionCode" to code,
            "signerSha256" to signer,
            "error" to reason,
        )
    }

    private fun installApk(path: String): Map<String, Any?> {
        val file = File(path)
        if (!file.isFile) {
            return mapOf("opened" to false, "needsPermission" to false, "error" to "Downloaded file is missing.")
        }
        val canonical = file.canonicalFile
        if (!isInCache(canonical)) {
            return mapOf("opened" to false, "needsPermission" to false, "error" to "Downloaded file is outside the app cache.")
        }
        if (!canInstallPackages()) {
            openInstallPermissionSettings()
            return mapOf("opened" to false, "needsPermission" to true, "error" to null)
        }
        val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", canonical)
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        return try {
            startActivity(intent)
            mapOf("opened" to true, "needsPermission" to false, "error" to null)
        } catch (e: ActivityNotFoundException) {
            mapOf("opened" to false, "needsPermission" to false, "error" to "No Android installer is available.")
        }
    }

    private fun isInCache(file: File): Boolean {
        val cache = cacheDir.canonicalFile
        return file.path.startsWith(cache.path + File.separator)
    }

    private fun invalidApk(message: String): Map<String, Any?> = mapOf(
        "valid" to false,
        "packageId" to "",
        "versionCode" to 0L,
        "signerSha256" to "",
        "error" to message,
    )

    private fun packageInfoFor(name: String): PackageInfo {
        val flags = signatureFlags()
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.getPackageInfo(name, PackageManager.PackageInfoFlags.of(flags.toLong()))
        } else {
            @Suppress("DEPRECATION")
            packageManager.getPackageInfo(name, flags)
        }
    }

    private fun archiveInfo(file: File): PackageInfo? {
        val flags = signatureFlags()
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.getPackageArchiveInfo(
                file.path,
                PackageManager.PackageInfoFlags.of(flags.toLong()),
            )
        } else {
            @Suppress("DEPRECATION")
            packageManager.getPackageArchiveInfo(file.path, flags)
        }
    }

    private fun signatureFlags(): Int {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            PackageManager.GET_SIGNING_CERTIFICATES
        } else {
            @Suppress("DEPRECATION")
            PackageManager.GET_SIGNATURES
        }
    }

    private fun versionCode(info: PackageInfo): Long {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.longVersionCode
        } else {
            @Suppress("DEPRECATION")
            info.versionCode.toLong()
        }
    }

    private fun signerSha256(info: PackageInfo): String? {
        val signatures: Array<Signature> = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.signingInfo?.apkContentsSigners ?: return null
        } else {
            @Suppress("DEPRECATION")
            info.signatures ?: return null
        }
        val signature = signatures.firstOrNull() ?: return null
        val digest = MessageDigest.getInstance("SHA-256").digest(signature.toByteArray())
        return digest.joinToString("") { byte -> "%02x".format(byte) }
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
        updaterChannel?.setMethodCallHandler(null)
        linksChannel?.setMethodCallHandler(null)
        linksChannel = null
        pending?.error("activity_closed", null, null)
        pending = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
