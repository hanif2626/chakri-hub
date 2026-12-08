package com.hanif.jobhub

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

class PinNotificationService : NotificationListenerService() {
    override fun onNotificationPosted(sbn: StatusBarNotification) {
        try {
            val extras = sbn.notification.extras
            val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
            val text = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()
                ?: extras.getCharSequence(Notification.EXTRA_TEXT)?.toString() ?: ""
            val prefs0 = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            // পেমেন্ট সম্পন্নের SMS বাংলা বা ইংরেজিতে, যেকোনো নম্বর থেকে আসতে পারে।
            val okMatch = Regex("""payment completed.*?User ID: ([A-Z0-9]+), Password: ([A-Z0-9]+)""", RegexOption.IGNORE_CASE).find(text)
                ?: Regex("""পেমেন্ট সম্পন্ন.*?ইউজার: ([A-Z0-9]+).*?পাসওয়ার্ড: ([A-Z0-9]+)""", RegexOption.DOT_MATCHES_ALL).find(text)
            if (okMatch != null) {
                prefs0.edit().putString(
                    "flutter.fee_success_json",
                    "{\"userId\":\"" + okMatch.groupValues[1] + "\",\"password\":\"" + okMatch.groupValues[2] + "\"}"
                ).apply()
                return
            }
            if (!title.contains("16222") && !text.contains("16222")) return
            val pinMatch = Regex("""PIN is (\d{8})""").find(text) ?: return
            val pin = pinMatch.groupValues[1]
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val keyword = prefs.getString("flutter.pending_fee_keyword", "") ?: ""
            if (keyword.isEmpty()) return
            val body = "$keyword YES $pin"
            val smsIntent = Intent(Intent.ACTION_SENDTO, Uri.parse("sms:16222")).apply {
                putExtra("sms_body", body)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            val pending = PendingIntent.getActivity(
                this, 16222, smsIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val manager = getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(
                NotificationChannel("fee_pin", "ফি নিশ্চিতকরণ", NotificationManager.IMPORTANCE_HIGH)
            )
            val notification = Notification.Builder(this, "fee_pin")
                .setSmallIcon(android.R.drawable.ic_dialog_info)
                .setContentTitle("ফিরতি SMS এসেছে")
                .setContentText("চাপ দিলেই দ্বিতীয় SMS তৈরি হয়ে যাবে: $body")
                .setContentIntent(pending)
                .setAutoCancel(true)
                .build()
            manager.notify(16222, notification)
        } catch (_: Exception) {
        }
    }
}
