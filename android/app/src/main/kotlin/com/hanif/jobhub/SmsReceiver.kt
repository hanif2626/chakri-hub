package com.hanif.jobhub

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony
import org.json.JSONArray
import org.json.JSONObject

/// 16222 থেকে আসা ফি-পেমেন্ট SMS ধরে সেভ রাখে; অ্যাপ খুললে/পোলিংয়ে পড়ে নেয়।
class SmsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        val messages = Telephony.Sms.Intents.getMessagesFromIntent(intent) ?: return
        val prefs = context.getSharedPreferences("sms_inbox", Context.MODE_PRIVATE)
        val arr = try {
            JSONArray(prefs.getString("items", "[]"))
        } catch (_: Exception) {
            JSONArray()
        }
        for (msg in messages) {
            val from = msg.originatingAddress ?: ""
            val body = msg.messageBody ?: ""
            if (from.contains("16222") || body.contains("PIN", true) ||
                body.contains("User ID", true)
            ) {
                arr.put(
                    JSONObject()
                        .put("from", from)
                        .put("body", body)
                        .put("at", System.currentTimeMillis())
                )
            }
        }
        prefs.edit().putString("items", arr.toString()).apply()
    }
}
