package com.hanif.jobhub

import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.view.autofill.AutofillManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "jobhub/install")
            .setMethodCallHandler { call, result ->
                if (call.method == "installApk") {
                    val path = call.argument<String>("path")
                    result.success(path != null && installApk(path))
                } else {
                    result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "jobhub/settings")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openAutofillSettings" -> result.success(openAutofillSettings())
                    "getAutofillStatus" -> result.success(getAutofillStatus())
                    else -> result.notImplemented()
                }
            }
    }

    private fun installApk(path: String): Boolean {
        return try {
            val file = File(path)
            if (!file.exists()) return false
            val uri: Uri = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
            } else {
                Uri.fromFile(file)
            }
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun getAutofillStatus(): Map<String, Any?> {
        val component = try {
            Settings.Secure.getString(contentResolver, "autofill_service")
                ?.let { ComponentName.unflattenFromString(it) }
        } catch (_: Exception) {
            null
        }
        val hasCurrent = component != null || try {
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                getSystemService(AutofillManager::class.java)
                    ?.hasEnabledAutofillServices() == true
        } catch (_: Exception) {
            false
        }
        val currentLabel = try {
            component?.packageName?.let { currentPackage ->
                packageManager.getApplicationLabel(
                    packageManager.getApplicationInfo(currentPackage, 0)
                ).toString()
            }
        } catch (_: Exception) {
            null
        }
        return mapOf(
            "isJobHub" to (component?.packageName == packageName),
            "hasCurrent" to hasCurrent,
            "currentLabel" to currentLabel
        )
    }

    private fun openAutofillSettings(): Boolean {
        return try {
            val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Intent(Settings.ACTION_REQUEST_SET_AUTOFILL_SERVICE).apply {
                    data = Uri.parse("package:$packageName")
                }
            } else {
                Intent(Settings.ACTION_SETTINGS)
            }
            startActivity(intent)
            true
        } catch (_: Exception) {
            try {
                startActivity(Intent(Settings.ACTION_SETTINGS))
                true
            } catch (_: Exception) {
                false
            }
        }
    }
}
