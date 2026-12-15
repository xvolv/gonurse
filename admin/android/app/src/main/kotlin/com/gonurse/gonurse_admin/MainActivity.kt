package com.gonurse.gonurse_admin

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Intent
import android.os.Bundle
import android.content.pm.PackageManager
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings
import android.provider.Telephony
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

private const val SMS_REQUEST = 41
private val SMS_PERMISSIONS = arrayOf(
    Manifest.permission.RECEIVE_SMS,
    Manifest.permission.READ_SMS,
)

class MainActivity : FlutterActivity() {
    private var permissionResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Loud channel for payment alerts (the server sends to "payments").
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel("payments", "Payments", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "New payments, automatic unlocks and payments to check"
            }
        )
    }

    private fun hasSms() = SMS_PERMISSIONS.all {
        checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == SMS_REQUEST) {
            permissionResult?.success(hasSms())
            permissionResult = null
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gonurse_admin/sms")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasPermission" -> result.success(hasSms())
                    "askPermission" -> {
                        if (hasSms()) {
                            result.success(true)
                        } else {
                            permissionResult?.success(false)
                            permissionResult = result
                            requestPermissions(SMS_PERMISSIONS, SMS_REQUEST)
                        }
                    }
                    "configure" -> {
                        SmsPusher.configure(
                            applicationContext,
                            call.argument<String>("url")!!,
                            call.argument<String>("key")!!,
                        )
                        result.success(null)
                    }
                    "status" -> result.success(
                        SmsPusher.status(applicationContext) + mapOf(
                            "batteryFree" to batteryFree(),
                        )
                    )
                    "flush" -> Thread {
                        val ok = SmsPusher.flush(applicationContext)
                        runOnUiThread { result.success(ok) }
                    }.start()
                    // Telebirr messages from the last [days] days, to catch
                    // any missed while the phone was off or the app was new.
                    "scanInbox" -> {
                        val days = call.argument<Int>("days") ?: 3
                        try {
                            result.success(scanInbox(days))
                        } catch (e: SecurityException) {
                            result.error("permission", "No SMS permission", null)
                        }
                    }
                    "openBatterySettings" -> {
                        startActivity(
                            Intent(
                                Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                                Uri.parse("package:$packageName"),
                            )
                        )
                        result.success(null)
                    }
                    "openAppSettings" -> {
                        startActivity(
                            Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.parse("package:$packageName"),
                            )
                        )
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun batteryFree(): Boolean =
        (getSystemService(POWER_SERVICE) as PowerManager)
            .isIgnoringBatteryOptimizations(packageName)

    private fun scanInbox(days: Int): List<Map<String, Any>> {
        val since = System.currentTimeMillis() - days * 24L * 3600 * 1000
        val out = mutableListOf<Map<String, Any>>()
        contentResolver.query(
            Telephony.Sms.Inbox.CONTENT_URI,
            arrayOf(Telephony.Sms.ADDRESS, Telephony.Sms.BODY, Telephony.Sms.DATE),
            "${Telephony.Sms.ADDRESS} = ? AND ${Telephony.Sms.DATE} > ?",
            arrayOf(SmsPusher.TELEBIRR, since.toString()),
            "${Telephony.Sms.DATE} DESC",
        )?.use { c ->
            while (c.moveToNext()) {
                out.add(
                    mapOf(
                        "sender" to c.getString(0),
                        "body" to c.getString(1),
                        "at" to c.getLong(2),
                    )
                )
            }
        }
        return out
    }
}
