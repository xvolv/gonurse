package com.gonurse.gonurse_admin

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

/**
 * Holds Telebirr SMS in a queue on the phone and sends them to the server's
 * admin function with the SMS key. Messages leave the queue only after the
 * server answered, so nothing is lost while offline.
 */
object SmsPusher {
    const val TELEBIRR = "127"
    private const val PREFS = "gonurse_sms"

    private fun prefs(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun configure(c: Context, url: String, key: String) {
        prefs(c).edit().putString("url", url).putString("key", key).apply()
    }

    fun isConfigured(c: Context) = prefs(c).getString("key", null) != null

    @Synchronized
    fun enqueue(c: Context, sender: String, body: String, at: Long) {
        val q = queue(c)
        q.put(JSONObject().put("sender", sender).put("body", body).put("at", at))
        prefs(c).edit().putString("queue", q.toString()).apply()
    }

    fun queue(c: Context) = JSONArray(prefs(c).getString("queue", "[]"))

    fun status(c: Context): Map<String, Any?> = mapOf(
        "configured" to isConfigured(c),
        "queued" to queue(c).length(),
        "lastPush" to prefs(c).getLong("lastPush", 0L),
        "lastError" to prefs(c).getString("lastError", null),
    )

    /** Sends everything queued. Call off the main thread. */
    @Synchronized
    fun flush(c: Context): Boolean {
        val p = prefs(c)
        val url = p.getString("url", null) ?: return false
        val key = p.getString("key", null) ?: return false
        val q = queue(c)
        if (q.length() == 0) return true
        val messages = JSONArray()
        for (i in 0 until q.length()) {
            val m = q.getJSONObject(i)
            messages.put(
                JSONObject()
                    .put("sender", m.getString("sender"))
                    .put("body", m.getString("body"))
                    .put("sms_at", iso(m.getLong("at")))
            )
        }
        return try {
            val conn = URL("$url/functions/v1/admin").openConnection() as HttpURLConnection
            conn.requestMethod = "POST"
            conn.connectTimeout = 15000
            conn.readTimeout = 20000
            conn.doOutput = true
            conn.setRequestProperty("Content-Type", "application/json")
            conn.setRequestProperty("x-sms-key", key)
            conn.outputStream.use {
                it.write(JSONObject().put("action", "sms").put("messages", messages)
                    .toString().toByteArray())
            }
            val code = conn.responseCode
            conn.disconnect()
            if (code == 200) {
                // Keep anything that arrived while sending.
                val now = queue(c)
                val rest = JSONArray()
                for (i in q.length() until now.length()) rest.put(now.get(i))
                p.edit().putString("queue", rest.toString())
                    .putLong("lastPush", System.currentTimeMillis())
                    .remove("lastError").apply()
                true
            } else {
                p.edit().putString("lastError", "Server answered $code").apply()
                false
            }
        } catch (e: Exception) {
            p.edit().putString("lastError", e.javaClass.simpleName).apply()
            false
        }
    }

    private fun iso(ms: Long): String {
        val f = java.text.SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ssXXX", java.util.Locale.US)
        return f.format(java.util.Date(ms))
    }
}
