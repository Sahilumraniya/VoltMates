package com.example.voltmate

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.telephony.TelephonyManager
import android.util.Log

class CallReceiver : BroadcastReceiver() {
    companion object {
        private const val TAG = "CallReceiver"
        private var callStatusListener: ((String?, String?) -> Unit)? = null

        fun setListener(listener: (String?, String?) -> Unit) {
            callStatusListener = listener
        }
    }

    override fun onReceive(context: Context?, intent: Intent?) {
        if (intent?.action == TelephonyManager.ACTION_PHONE_STATE_CHANGED) {
            val extras = intent.extras
            if (extras != null) {
                for (key in extras.keySet()) {
                    Log.d(TAG, "Native CallReceiver Extra: $key = ${extras.get(key)}")
                }
            }

            val state = intent.getStringExtra(TelephonyManager.EXTRA_STATE)
            var incomingNumber = intent.getStringExtra(TelephonyManager.EXTRA_INCOMING_NUMBER)
            
            // On some devices/versions, the number might be in a different key
            if (incomingNumber == null && extras != null) {
                incomingNumber = extras.getString("incoming_number")
            }

            Log.d(TAG, "Native CallReceiver Summary: State=$state, Number=$incomingNumber")
            
            // Push to listener if it exists
            callStatusListener?.invoke(state, incomingNumber)
        }
    }
}
