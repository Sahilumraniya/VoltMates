package com.example.voltmate

import android.content.Context
import android.telecom.TelecomManager
import android.os.Build
import android.util.Log
import androidx.annotation.NonNull
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {
    private val CHANNEL = "com.voltmate/call"
    private val EVENT_CHANNEL = "com.voltmate/call_stream"

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        // Event Channel for incoming calls
        io.flutter.plugin.common.EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL).setStreamHandler(
            object : io.flutter.plugin.common.EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: io.flutter.plugin.common.EventChannel.EventSink?) {
                    CallReceiver.setListener { state, number ->
                        val data = mapOf(
                            "state" to (state ?: "UNKNOWN"),
                            "number" to (number ?: "")
                        )
                        events?.success(data)
                    }
                }

                override fun onCancel(arguments: Any?) {
                    CallReceiver.setListener { _, _ -> }
                }
            }
        )

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "acceptCall" -> {
                    if (acceptCall()) {
                        result.success(true)
                    } else {
                        result.error("UNAVAILABLE", "TelecomManager not available or permission denied", null)
                    }
                }
                "rejectCall" -> {
                    if (rejectCall()) {
                        result.success(true)
                    } else {
                        result.error("UNAVAILABLE", "TelecomManager not available or permission denied", null)
                    }
                }
                "getLastIncomingCall" -> {
                    val lastCall = getLastIncomingCall()
                    result.success(lastCall)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun getLastIncomingCall(): String? {
        val twoMinutesAgo = System.currentTimeMillis() - (120 * 1000)
        Log.d("MainActivity", "🔍 Querying Call Log since: $twoMinutesAgo (Current: ${System.currentTimeMillis()})")
        val cursor = contentResolver.query(
            android.provider.CallLog.Calls.CONTENT_URI,
            arrayOf(android.provider.CallLog.Calls.NUMBER, android.provider.CallLog.Calls.DATE),
            "${android.provider.CallLog.Calls.TYPE} = ? AND ${android.provider.CallLog.Calls.DATE} > ?",
            arrayOf(android.provider.CallLog.Calls.INCOMING_TYPE.toString(), twoMinutesAgo.toString()),
            "${android.provider.CallLog.Calls.DATE} DESC"
        )
        cursor?.use {
            if (it.moveToFirst()) {
                val numberIndex = it.getColumnIndex(android.provider.CallLog.Calls.NUMBER)
                val dateIndex = it.getColumnIndex(android.provider.CallLog.Calls.DATE)
                if (numberIndex != -1 && dateIndex != -1) {
                    val number = it.getString(numberIndex)
                    val date = it.getLong(dateIndex)
                    Log.d("MainActivity", "🎯 Found RECENT call in log: $number, Date: $date")
                    return number
                }
            }
        }
        Log.w("MainActivity", "⚠️ No recent (last 120s) call found in log.")
        return null
    }

    private fun acceptCall(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val telecomManager = getSystemService(Context.TELECOM_SERVICE) as TelecomManager?
            return try {
                if (checkSelfPermission(android.Manifest.permission.ANSWER_PHONE_CALLS) == android.content.pm.PackageManager.PERMISSION_GRANTED) {
                    telecomManager?.acceptRingingCall()
                    true
                } else {
                    requestPermissions(arrayOf(android.Manifest.permission.ANSWER_PHONE_CALLS), 101)
                    false
                }
            } catch (e: Exception) {
                e.printStackTrace()
                false
            }
        }
        return false
    }

    private fun rejectCall(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val telecomManager = getSystemService(Context.TELECOM_SERVICE) as TelecomManager?
            return try {
                if (checkSelfPermission(android.Manifest.permission.ANSWER_PHONE_CALLS) == android.content.pm.PackageManager.PERMISSION_GRANTED) {
                    telecomManager?.endCall()
                    true
                } else {
                    requestPermissions(arrayOf(android.Manifest.permission.ANSWER_PHONE_CALLS), 101)
                    false
                }
            } catch (e: Exception) {
                e.printStackTrace()
                false
            }
        }
        return false
    }

    override fun onStart() {
        super.onStart()
        // Ensure permissions are requested natively if Dart fails
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val permissions = mutableListOf(
                android.Manifest.permission.READ_PHONE_STATE,
                android.Manifest.permission.READ_CALL_LOG,
                android.Manifest.permission.READ_CONTACTS
            )
            val toRequest = permissions.filter { checkSelfPermission(it) != android.content.pm.PackageManager.PERMISSION_GRANTED }
            if (toRequest.isNotEmpty()) {
                requestPermissions(toRequest.toTypedArray(), 100)
            }
        }
    }
}
