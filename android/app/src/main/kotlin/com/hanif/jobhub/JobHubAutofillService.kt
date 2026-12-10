package com.hanif.jobhub

import android.app.assist.AssistStructure
import android.os.CancellationSignal
import android.service.autofill.AutofillService
import android.service.autofill.Dataset
import android.service.autofill.FillCallback
import android.service.autofill.FillRequest
import android.service.autofill.FillResponse
import android.service.autofill.SaveCallback
import android.service.autofill.SaveRequest
import android.view.autofill.AutofillId
import android.view.autofill.AutofillValue
import android.widget.RemoteViews
import org.json.JSONObject

/**
 * চাকরির ফর্মে প্রোফাইলের তথ্য বসানোর অটোফিল সার্ভিস।
 * প্রোফাইল Flutter-এর shared_preferences থেকে পড়া হয়
 * (FlutterSharedPreferences-এ "flutter.profiles_v2" কী-তে JSON তালিকা)।
 */
class JobHubAutofillService : AutofillService() {

    override fun onFillRequest(
        request: FillRequest,
        cancellationSignal: CancellationSignal,
        callback: FillCallback
    ) {
        try {
            val structure = request.fillContexts.lastOrNull()?.structure
            if (structure == null) {
                callback.onSuccess(null)
                return
            }
            val profile = loadDefaultProfile()
            if (profile == null) {
                callback.onSuccess(null)
                return
            }
            val fields = mutableListOf<Pair<AutofillId, String>>()
            collectFields(structure, profile, fields)
            if (fields.isEmpty()) {
                callback.onSuccess(null)
                return
            }
            val presentation = RemoteViews(packageName, android.R.layout.simple_list_item_1).apply {
                setTextViewText(android.R.id.text1, "Job Hub প্রোফাইল দিয়ে পূরণ")
            }
            val datasetBuilder = Dataset.Builder(presentation)
            var added = false
            for ((id, value) in fields) {
                if (value.isNotEmpty()) {
                    datasetBuilder.setValue(id, AutofillValue.forText(value))
                    added = true
                }
            }
            if (!added) {
                callback.onSuccess(null)
                return
            }
            val response = FillResponse.Builder()
                .addDataset(datasetBuilder.build())
                .build()
            callback.onSuccess(response)
        } catch (_: Exception) {
            callback.onSuccess(null)
        }
    }

    override fun onSaveRequest(request: SaveRequest, callback: SaveCallback) {
        callback.onSuccess()
    }

    private fun loadDefaultProfile(): JSONObject? {
        return try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
            val raw = prefs.getStringSet("flutter.profiles_v2", null) ?: return null
            var fallback: JSONObject? = null
            for (item in raw) {
                // shared_preferences তালিকার প্রতিটি আইটেমে prefix থাকতে পারে
                val jsonStart = item.indexOf('{')
                if (jsonStart < 0) continue
                val obj = JSONObject(item.substring(jsonStart))
                if (fallback == null) fallback = obj
                if (obj.optBoolean("isDefault", false)) return obj.optJSONObject("values")
            }
            fallback?.optJSONObject("values")
        } catch (_: Exception) {
            null
        }
    }

    private fun valueFor(values: JSONObject, key: String): String {
        fun get(k: String) = values.optString(k, "").trim()
        return when (key) {
            "nidHas" -> if (get("nid").isNotEmpty()) "Yes" else get("nidHas")
            "birthRegHas" -> if (get("birthReg").isNotEmpty()) "Yes"
                else get("birthRegHas").ifEmpty { if (get("nid").isNotEmpty()) "No" else "" }
            "passportHas" -> if (get("passportNo").isNotEmpty()) "Yes"
                else get("passportHas").ifEmpty { if (get("nid").isNotEmpty()) "No" else "" }
            else -> get(key)
        }
    }

    private fun collectFields(
        structure: AssistStructure,
        profile: JSONObject,
        out: MutableList<Pair<AutofillId, String>>
    ) {
        for (i in 0 until structure.windowNodeCount) {
            val root = structure.getWindowNodeAt(i).rootViewNode
            walk(root, profile, out)
        }
    }

    private fun walk(
        node: AssistStructure.ViewNode,
        profile: JSONObject,
        out: MutableList<Pair<AutofillId, String>>
    ) {
        val id = node.autofillId
        if (id != null && (node.autofillType == android.view.View.AUTOFILL_TYPE_TEXT ||
                node.autofillType == android.view.View.AUTOFILL_TYPE_LIST)
        ) {
            val key = keyForNode(node)
            if (key != null) {
                val value = valueFor(profile, key)
                if (value.isNotEmpty()) out.add(id to value)
            }
        }
        for (i in 0 until node.childCount) {
            walk(node.getChildAt(i), profile, out)
        }
    }

    private fun keyForNode(node: AssistStructure.ViewNode): String? {
        val hints = node.autofillHints?.joinToString(" ")?.lowercase() ?: ""
        val label = buildString {
            append(node.hint ?: "")
            append(' ')
            append(node.text?.toString() ?: "")
            append(' ')
            append(node.idEntry ?: "")
            append(' ')
            append(node.className ?: "")
        }.lowercase()
        val hay = "$hints $label"
        fun has(vararg words: String) = words.any { hay.contains(it) }

        // Present/Permanent ঠিকানা আগে চেনা দরকার (district/upazila দুই জায়গায় থাকে)
        val permanent = has("permanent", "স্থায়ী")
        val present = has("present", "বর্তমান")
        return when {
            has("spouse") -> "spouseName"
            has("father") -> "fatherEn"
            has("mother") -> "motherEn"
            has("birth registration", "birth reg", "জন্মনিবন্ধন") ->
                if (has("yes", "no", "select")) "birthRegHas" else "birthReg"
            has("passport") ->
                if (has("yes", "no", "select")) "passportHas" else "passportNo"
            has("national id", "nid", "জাতীয় পরিচয়") ->
                if (has("yes", "no", "select")) "nidHas" else "nid"
            has("date of birth", "dob", "জন্মতারিখ") -> "dob"
            has("mobile", "phone", "মোবাইল") -> "mobile"
            has("email", "ইমেইল") -> "email"
            has("marital") -> "maritalStatus"
            has("gender", "লিঙ্গ") -> "gender"
            has("religion", "ধর্ম") -> "religion"
            has("nationality", "জাতীয়তা") -> "nationality"
            has("quota", "কোটা") -> "quota"
            has("departmental") -> "departmentalStatus"
            has("care of") -> if (permanent) "permanentCareOf" else "presentCareOf"
            has("village", "road", "house", "গ্রাম") ->
                if (permanent) "permanentVillage" else "presentVillage"
            has("post office", "ডাকঘর") ->
                if (permanent) "permanentPostOffice" else "presentPostOffice"
            has("post code", "postcode", "পোস্ট কোড") ->
                if (permanent) "permanentPostCode" else "presentPostCode"
            has("upazila", "thana", "উপজেলা") ->
                if (permanent) "permanentUpazila" else "presentUpazila"
            has("district", "জেলা") ->
                if (permanent) "permanentDistrict" else "presentDistrict"
            has("jsc", "j.s.c", "jdc", "j.d.c") && has("roll") -> "jscRoll"
            has("jsc", "j.s.c", "jdc", "j.d.c") && has("reg") -> "jscReg"
            has("jsc", "j.s.c", "jdc", "j.d.c") && has("board") -> "jscBoard"
            has("jsc", "j.s.c", "jdc", "j.d.c") && has("group") -> "jscGroup"
            has("jsc", "j.s.c", "jdc", "j.d.c") && has("year") -> "jscYear"
            has("jsc", "j.s.c", "jdc", "j.d.c") && has("gpa", "result") -> "jscGpa"
            has("jsc", "j.s.c", "jdc", "j.d.c") -> "jscExam"
            has("ssc", "s.s.c") && has("roll") -> "sscRoll"
            has("ssc", "s.s.c") && has("reg") -> "sscReg"
            has("ssc", "s.s.c") && has("board") -> "sscBoard"
            has("ssc", "s.s.c") && has("group") -> "sscGroup"
            has("ssc", "s.s.c") && has("year") -> "sscYear"
            has("ssc", "s.s.c") && has("gpa", "result") -> "sscGpa"
            has("ssc", "s.s.c") -> "sscExam"
            has("hsc", "h.s.c") && has("roll") -> "hscRoll"
            has("hsc", "h.s.c") && has("reg") -> "hscReg"
            has("hsc", "h.s.c") && has("board") -> "hscBoard"
            has("hsc", "h.s.c") && has("group") -> "hscGroup"
            has("hsc", "h.s.c") && has("year") -> "hscYear"
            has("hsc", "h.s.c") && has("gpa", "result") -> "hscGpa"
            has("hsc", "h.s.c") -> "hscExam"
            has("applicant", "name", "নাম") -> "nameEn"
            else -> null
        }
    }
}
