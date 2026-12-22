package com.imeihub.app

import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PersistableBundle
import android.provider.Settings
import android.view.WindowManager
import androidx.activity.result.contract.ActivityResultContracts
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import kotlin.concurrent.thread

/** A fragment activity, because the fingerprint dialog of `local_auth` needs one. */
class MainActivity : FlutterFragmentActivity() {
    private class Saving(val bytes: ByteArray, val result: MethodChannel.Result)

    private var saving: Saving? = null

    private val chooseFile = registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { answer ->
        val current = saving ?: return@registerForActivityResult
        saving = null
        val address = answer.data?.data
        if (answer.resultCode != RESULT_OK || address == null) current.result.success(null) else write(address, current)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        // Android fades its launch screen out. Flutter's first frame shows the same mark in the same place, so it can simply go.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            splashScreen.setOnExitAnimationListener { it.remove() }
        }
        super.onCreate(savedInstanceState)
        // Before the first layout, so that Flutter's mark does not stand higher than Android's for a moment. Flutter itself asks for
        // it only later.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            window.setDecorFitsSystemWindows(false)
        }
    }

    /** The other side of `lib/app/ui/device/phone_channel.dart`. */
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.imeihub.app/phone").setMethodCallHandler { call, result ->
            when (call.method) {
                "openMailApp" ->
                    result.success(start(Intent.makeMainSelectorActivity(Intent.ACTION_MAIN, Intent.CATEGORY_APP_EMAIL)))
                "shareText" -> {
                    val text = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, call.arguments<String>())
                    start(Intent.createChooser(text, null))
                    result.success(null)
                }
                "copySecret" -> {
                    copySecret(call.arguments<String>().orEmpty())
                    result.success(null)
                }
                "save" -> save(call, result)
                "open" -> result.success(open(Uri.parse(call.argument<String>("address")), call.argument<String>("mimeType")))
                "hideInRecents" -> {
                    hideInRecents(call.arguments<Boolean>() == true)
                    result.success(null)
                }
                "openSettings" -> {
                    start(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null)))
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun start(intent: Intent): Boolean =
        try {
            startActivity(intent)
            true
        } catch (_: ActivityNotFoundException) {
            false
        }

    private fun copySecret(text: String) {
        val clip = ClipData.newPlainText("", text)
        clip.description.extras = PersistableBundle().apply {
            // `ClipDescription.EXTRA_IS_SENSITIVE`, which has this value on every version.
            putBoolean("android.content.extra.IS_SENSITIVE", true)
        }
        getSystemService(ClipboardManager::class.java).setPrimaryClip(clip)
    }

    /** Before Android 13 only a secure window stays out of the recent apps, and that one takes no screenshots either. */
    private fun hideInRecents(hide: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            setRecentsScreenshotEnabled(!hide)
        } else if (hide) {
            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
    }

    private fun save(call: MethodCall, result: MethodChannel.Result) {
        if (saving != null) return result.error("busy", "Another file is being saved", null)
        val choose = Intent(Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType(call.argument<String>("mimeType"))
            .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
        saving = Saving(call.argument<ByteArray>("bytes")!!, result)
        try {
            chooseFile.launch(choose)
        } catch (_: ActivityNotFoundException) {
            saving = null
            result.error("no_app", "The phone has no app to save a file with", null)
        }
    }

    private fun write(address: Uri, saving: Saving) {
        thread {
            val problem = try {
                val target = contentResolver.openOutputStream(address, "wt") ?: throw IOException("The file cannot be opened")
                target.use { it.write(saving.bytes) }
                null
            } catch (failure: IOException) {
                failure
            } catch (failure: SecurityException) {
                failure
            }
            runOnUiThread {
                if (problem == null) saving.result.success(address.toString()) else saving.result.error("write", problem.message, null)
            }
        }
    }

    private fun open(address: Uri, mimeType: String?): Boolean =
        start(Intent(Intent.ACTION_VIEW).setDataAndType(address, mimeType).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
}
