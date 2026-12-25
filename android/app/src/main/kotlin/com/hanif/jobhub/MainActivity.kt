package com.hanif.jobhub

import android.Manifest
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.telephony.SmsManager
import android.telephony.SubscriptionManager
import android.view.autofill.AutofillManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import org.json.JSONArray
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.pdf.PdfDocument
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "jobhub/install")
            .setMethodCallHandler { call, result ->
                if (call.method == "installApk") {
                    val path = call.argument<String>("path")
                    result.success(path != null && installApk(path))
                } else if (call.method == "getVersionCode") {
                    result.success(installedVersionCode())
                } else {
                    result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "jobhub/sms")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasPermissions" -> result.success(hasSmsPermissions())
                    "requestPermissions" -> {
                        ActivityCompat.requestPermissions(
                            this,
                            arrayOf(
                                Manifest.permission.SEND_SMS,
                                Manifest.permission.RECEIVE_SMS,
                                Manifest.permission.READ_PHONE_STATE
                            ),
                            4242
                        )
                        result.success(true)
                    }
                    "getSims" -> result.success(getSims())
                    "sendSms" -> result.success(
                        sendSms(
                            call.argument<String>("number") ?: "16222",
                            call.argument<String>("body") ?: "",
                            call.argument<Int>("subId")
                        )
                    )
                    "drainInbox" -> result.success(drainInbox())
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "jobhub/pdf_stamp")
            .setMethodCallHandler { call, result ->
                if (call.method == "stampPdf") {
                    val path = call.argument<String>("path")
                    Thread {
                        val out = if (path == null) null else stampPdf(path)
                        runOnUiThread { result.success(out) }
                    }.start()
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

    /// PDF-এর প্রতিটা পেজের নিচে Job Hub branding বসানো কপি বানায়।
    /// মূল পেজ ছবি হিসেবে উপরে, নিচে আলাদা footer band — আসল
    /// লেখা ঢাকা পড়ে না। ব্যর্থ হলে null (Dart আসল ফাইল শেয়ার করে)।
    private fun stampPdf(path: String): String? {
        return try {
            val src = File(path)
            if (!src.exists()) return null
            val pfd = ParcelFileDescriptor.open(src, ParcelFileDescriptor.MODE_READ_ONLY)
            val renderer = PdfRenderer(pfd)
            if (renderer.pageCount == 0 || renderer.pageCount > 40) {
                renderer.close(); pfd.close(); return null
            }
            val doc = PdfDocument()
            val footerH = 34
            val icon = try {
                val d = packageManager.getApplicationIcon(packageName)
                val b = Bitmap.createBitmap(48, 48, Bitmap.Config.ARGB_8888)
                val c = Canvas(b)
                d.setBounds(0, 0, 48, 48); d.draw(c); b
            } catch (_: Exception) { null }
            // Watermark-এর জন্য বড় আকারে আসল launcher icon
            // (নীল বৃত্তে সাদা ব্যাগ) — promo icon নয়।
            val wmIcon = try {
                val d = packageManager.getApplicationIcon(packageName)
                val b = Bitmap.createBitmap(256, 256, Bitmap.Config.ARGB_8888)
                val c = Canvas(b)
                d.setBounds(0, 0, 256, 256); d.draw(c); b
            } catch (_: Exception) { null }
            for (i in 0 until renderer.pageCount) {
                val page = renderer.openPage(i)
                val scale = 2
                val bmp = Bitmap.createBitmap(
                    page.width * scale, page.height * scale,
                    Bitmap.Config.ARGB_8888)
                bmp.eraseColor(Color.WHITE)
                page.render(bmp, null, null, PdfRenderer.Page.RENDER_MODE_FOR_PRINT)
                page.close()
                val info = PdfDocument.PageInfo.Builder(
                    page.width, page.height + footerH, i + 1).create()
                val outPage = doc.startPage(info)
                val canvas = outPage.canvas
                canvas.drawColor(Color.WHITE)
                canvas.drawBitmap(bmp, null,
                    Rect(0, 0, page.width, page.height), null)
                bmp.recycle()
                // Watermark: প্রতি পেজে একটাই, মাঝখানে, ~২৮° বাঁকা।
                // আসল logo রঙিন কিন্তু হালকা (~২৫% opacity), পাশে
                // "Job Hub" কালো লেখা আরো হালকা (~১৬%) — নিচের
                // আসল লেখা পড়তে অসুবিধা হবে না (মালিকের অনুমোদিত demo)।
                run {
                    val wmText = Paint().apply {
                        color = Color.BLACK; alpha = 42
                        textSize = page.width * 0.085f
                        isFakeBoldText = true; isAntiAlias = true
                    }
                    val logoSize = page.width * 0.14f
                    val gap = page.width * 0.03f
                    val textW = wmText.measureText("Job Hub")
                    val totalW = logoSize + gap + textW
                    canvas.save()
                    canvas.translate(page.width / 2f, page.height / 2f)
                    canvas.rotate(-28f)
                    if (wmIcon != null) {
                        val logoPaint = Paint().apply {
                            alpha = 64; isAntiAlias = true; isFilterBitmap = true
                        }
                        canvas.drawBitmap(
                            wmIcon, null,
                            android.graphics.RectF(
                                -totalW / 2f, -logoSize / 2f,
                                -totalW / 2f + logoSize, logoSize / 2f),
                            logoPaint)
                    }
                    val fm = wmText.fontMetrics
                    canvas.drawText(
                        "Job Hub",
                        -totalW / 2f + logoSize + gap,
                        -(fm.ascent + fm.descent) / 2f,
                        wmText)
                    canvas.restore()
                }
                val line = Paint().apply { color = Color.rgb(0, 148, 68); strokeWidth = 1.5f }
                canvas.drawLine(0f, page.height.toFloat(),
                    page.width.toFloat(), page.height.toFloat(), line)
                if (icon != null) {
                    canvas.drawBitmap(icon, null,
                        Rect(10, page.height + 5, 34, page.height + 29), null)
                }
                val title = Paint().apply {
                    color = Color.rgb(0, 110, 50); textSize = 13f
                    isFakeBoldText = true; isAntiAlias = true
                }
                canvas.drawText("Job Hub", 40f, page.height + 16f, title)
                val sub = Paint().apply {
                    color = Color.DKGRAY; textSize = 8.5f; isAntiAlias = true
                }
                canvas.drawText(
                    "সরকারি চাকরির সার্কুলার ও আবেদন সহায়ক অ্যাপ  •  " +
                    "github.com/hanif2626/chakri-hub/releases/latest",
                    40f, page.height + 28f, sub)
                doc.finishPage(outPage)
            }
            renderer.close(); pfd.close()
            val outFile = File(cacheDir, "jobhub-stamped-${System.currentTimeMillis()}.pdf")
            FileOutputStream(outFile).use { doc.writeTo(it) }
            doc.close()
            if (outFile.length() > 0) outFile.absolutePath else null
        } catch (_: Exception) {
            null
        }
    }

    private fun hasSmsPermissions(): Boolean {
        return ContextCompat.checkSelfPermission(
            this, Manifest.permission.SEND_SMS
        ) == PackageManager.PERMISSION_GRANTED &&
            ContextCompat.checkSelfPermission(
                this, Manifest.permission.RECEIVE_SMS
            ) == PackageManager.PERMISSION_GRANTED
    }

    private fun getSims(): List<Map<String, Any?>> {
        return try {
            val sm = getSystemService(SubscriptionManager::class.java)
            (sm?.activeSubscriptionInfoList ?: emptyList()).map { info ->
                mapOf(
                    "subId" to info.subscriptionId,
                    "slot" to info.simSlotIndex,
                    "carrier" to (info.carrierName?.toString() ?: ""),
                    "display" to (info.displayName?.toString() ?: "")
                )
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun sendSms(number: String, body: String, subId: Int?): Boolean {
        return try {
            val manager = if (subId != null && subId >= 0) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    getSystemService(SmsManager::class.java)
                        .createForSubscriptionId(subId)
                } else {
                    @Suppress("DEPRECATION")
                    SmsManager.getSmsManagerForSubscriptionId(subId)
                }
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                getSystemService(SmsManager::class.java)
            } else {
                @Suppress("DEPRECATION")
                SmsManager.getDefault()
            }
            manager.sendTextMessage(number, null, body, null, null)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun drainInbox(): List<Map<String, Any?>> {
        val prefs = getSharedPreferences("sms_inbox", Context.MODE_PRIVATE)
        val raw = prefs.getString("items", "[]") ?: "[]"
        prefs.edit().putString("items", "[]").apply()
        return try {
            val arr = JSONArray(raw)
            (0 until arr.length()).map { i ->
                val o = arr.getJSONObject(i)
                mapOf(
                    "from" to o.optString("from"),
                    "body" to o.optString("body"),
                    "at" to o.optLong("at")
                )
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    /// ফোনে ইনস্টল করা এই অ্যাপের আসল versionCode (pubspec-এর +নম্বর)।
    /// আপডেট চেক এটাই ব্যবহার করে, যাতে সর্বশেষ সংস্করণ ইনস্টল থাকলে
    /// আপডেট পেজ আর না আসে।
    private fun installedVersionCode(): Long {
        return try {
            val info = packageManager.getPackageInfo(packageName, 0)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                info.longVersionCode
            } else {
                @Suppress("DEPRECATION")
                info.versionCode.toLong()
            }
        } catch (_: Exception) {
            0L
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
