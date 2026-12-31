package com.tyreit.partner

import android.os.Handler
import android.os.Looper
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage

/** Receives the server's messages, also when the app is closed. */
class PushService : FirebaseMessagingService() {
    override fun onMessageReceived(message: RemoteMessage) {
        val data = message.data
        // With the app in front, its own alert rings; a ring already showing is kept up.
        val inFront = MainActivity.visible && !Alerts.ringing(this)
        if (!inFront || data["type"] == "stop" || data["type"] == "test") Alerts.show(this, data)
        news()
    }

    override fun onNewToken(token: String) = news()

    private fun news() {
        Handler(Looper.getMainLooper()).post { MainActivity.channel?.invokeMethod("news", null) }
    }
}
