package com.gonurse.gonurse_admin

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony

/**
 * Wakes up for every incoming SMS, even when the app is closed. Keeps only
 * Telebirr's (from 127), joins multi-part messages, queues and sends them.
 */
class SmsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        val parts = Telephony.Sms.Intents.getMessagesFromIntent(intent) ?: return
        val fromTelebirr = parts.filter { it.originatingAddress == SmsPusher.TELEBIRR }
        if (fromTelebirr.isEmpty()) return
        val body = fromTelebirr.joinToString("") { it.messageBody ?: "" }
        SmsPusher.enqueue(context, SmsPusher.TELEBIRR, body, fromTelebirr.first().timestampMillis)
        val pending = goAsync()
        Thread {
            try {
                SmsPusher.flush(context.applicationContext)
            } finally {
                pending.finish()
            }
        }.start()
    }
}
