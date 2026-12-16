package com.gonurse.gonurse

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import android.provider.Settings
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    /** PDFs opened with or shared to GoNurse, not yet taken by Flutter. */
    private val pending = mutableListOf<Uri>()
    private var incoming: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        // The Android ID stays the same across reinstalls of the app, so the
        // device code (and its unlock code) survives one (see access.dart).
        MethodChannel(messenger, "gonurse/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "androidId" -> result.success(
                        Settings.Secure.getString(contentResolver, Settings.Secure.ANDROID_ID)
                    )
                    // Opens an installed app (DeepSeek); false when it isn't
                    // installed, so the caller opens the website instead.
                    "openApp" -> {
                        val launch = packageManager.getLaunchIntentForPackage(
                            call.arguments as String
                        )
                        if (launch == null) {
                            result.success(false)
                        } else {
                            try {
                                startActivity(launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                                result.success(true)
                            } catch (e: Exception) {
                                result.success(false)
                            }
                        }
                    }
                    // Hands text to an app's share screen (DeepSeek puts it
                    // in its message box); false when the app can't take it.
                    "shareText" -> {
                        val send = Intent(Intent.ACTION_SEND).apply {
                            type = "text/plain"
                            putExtra(Intent.EXTRA_TEXT, call.argument<String>("text"))
                            setPackage(call.argument<String>("package"))
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        try {
                            startActivity(send)
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                    // The installed version, e.g. "1.1.0" (app updates).
                    "appVersion" -> result.success(
                        packageManager.getPackageInfo(packageName, 0).versionName
                    )
                    // Opens Android's installer for a downloaded update (an
                    // APK in cache/update, shared through the FileProvider).
                    "installApk" -> {
                        try {
                            val file = File(call.arguments as String)
                            val uri = FileProvider.getUriForFile(this, "$packageName.files", file)
                            // INSTALL_PACKAGE goes straight to Android's own
                            // installer; a plain VIEW would offer every app
                            // that claims APK files (file managers, WPS ...).
                            @Suppress("DEPRECATION")
                            startActivity(
                                Intent(Intent.ACTION_INSTALL_PACKAGE).apply {
                                    setDataAndType(uri, "application/vnd.android.package-archive")
                                    addFlags(
                                        Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                            Intent.FLAG_ACTIVITY_NEW_TASK
                                    )
                                }
                            )
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("install", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        // The screen stays on while she reads (lib/widgets/keep_screen_on.dart).
        MethodChannel(messenger, "gonurse/screen")
            .setMethodCallHandler { call, result ->
                if (call.method == "keepOn") {
                    if (call.arguments == true) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    }
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
        // PDFs from other apps (see lib/features/my_pdfs/incoming.dart).
        incoming = MethodChannel(messenger, "gonurse/incoming").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "take" -> take(result)
                    "send" -> send(
                        call.argument<String>("path")!!,
                        call.argument<String>("name")!!,
                        result,
                    )
                    else -> result.notImplemented()
                }
            }
        }
        collect(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (collect(intent)) incoming?.invokeMethod("arrived", null)
    }

    /** Keeps the PDFs an intent brings. True when there were any. */
    private fun collect(intent: Intent?): Boolean {
        if (intent == null) return false
        val uris = mutableListOf<Uri>()
        when (intent.action) {
            Intent.ACTION_VIEW -> intent.data?.let { uris.add(it) }
            Intent.ACTION_SEND -> stream(intent)?.let { uris.add(it) }
            Intent.ACTION_SEND_MULTIPLE -> streams(intent)?.let { uris.addAll(it) }
        }
        // Handled once: a rotation or a return must not add it again.
        intent.action = Intent.ACTION_MAIN
        pending.addAll(uris)
        return uris.isNotEmpty()
    }

    @Suppress("DEPRECATION")
    private fun stream(intent: Intent): Uri? =
        if (Build.VERSION.SDK_INT >= 33) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            intent.getParcelableExtra(Intent.EXTRA_STREAM)
        }

    @Suppress("DEPRECATION")
    private fun streams(intent: Intent): List<Uri>? =
        if (Build.VERSION.SDK_INT >= 33) {
            intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM)
        }

    /**
     * Copies the waiting PDFs into the app's cache (off the main thread: a
     * book can be large) and answers with [{name, path}]. Flutter then moves
     * each copy into My files.
     */
    private fun take(result: MethodChannel.Result) {
        val uris = pending.toList()
        pending.clear()
        if (uris.isEmpty()) {
            result.success(emptyList<Map<String, String>>())
            return
        }
        val main = Handler(Looper.getMainLooper())
        Thread {
            val dir = File(cacheDir, "incoming").apply { mkdirs() }
            val files = mutableListOf<Map<String, String>>()
            for ((i, uri) in uris.withIndex()) {
                try {
                    val name = displayName(uri) ?: "PDF.pdf"
                    val out = File(dir, "${System.currentTimeMillis()}_${i}.pdf")
                    contentResolver.openInputStream(uri)?.use { input ->
                        out.outputStream().use { input.copyTo(it) }
                    } ?: continue
                    files.add(mapOf("name" to name, "path" to out.absolutePath))
                } catch (e: Exception) {
                    // One unreadable file must not stop the others.
                }
            }
            main.post { result.success(files) }
        }.start()
    }

    /**
     * Opens Android's share sheet for the PDF at [path], named [name] (a
     * copy in cache/send, the one folder shared_files.xml lets others read).
     */
    private fun send(path: String, name: String, result: MethodChannel.Result) {
        val main = Handler(Looper.getMainLooper())
        // Copying a book takes a moment: not on the main thread.
        Thread {
            try {
                val dir = File(cacheDir, "send").apply {
                    mkdirs()
                    listFiles()?.forEach { it.delete() } // earlier sends
                }
                val safe = name.replace(Regex("[\\\\/:*?\"<>|]"), "_").trim().ifEmpty { "PDF" }
                val copy = File(dir, if (safe.endsWith(".pdf", true)) safe else "$safe.pdf")
                File(path).copyTo(copy, overwrite = true)
                val uri = FileProvider.getUriForFile(this, "$packageName.files", copy)
                val intent = Intent(Intent.ACTION_SEND).apply {
                    type = "application/pdf"
                    putExtra(Intent.EXTRA_STREAM, uri)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                main.post {
                    try {
                        startActivity(Intent.createChooser(intent, "Send $name"))
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("send", e.message, null)
                    }
                }
            } catch (e: Exception) {
                main.post { result.error("send", e.message, null) }
            }
        }.start()
    }

    private fun displayName(uri: Uri): String? {
        if (uri.scheme == "file") return uri.lastPathSegment
        return try {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { c -> if (c.moveToFirst()) c.getString(0) else null }
        } catch (e: Exception) {
            null
        }
    }
}
