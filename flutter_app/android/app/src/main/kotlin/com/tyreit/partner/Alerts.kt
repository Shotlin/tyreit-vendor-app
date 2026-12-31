package com.tyreit.partner

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build

/** The notifications of an order alert, in the language the app is set to. */
object Alerts {
    const val RING = "orders_ring_1"
    private const val NEWS = "updates_1"
    private const val RING_ID = 1
    private const val NEWS_ID = 2
    private val buzz = longArrayOf(0, 600, 300, 600, 300, 900)

    private fun manager(c: Context) = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    fun words(c: Context) = c.getSharedPreferences("alerts", Context.MODE_PRIVATE)

    private fun sound(c: Context) = Uri.parse("android.resource://${c.packageName}/raw/order_ring")

    /** The alarm volume is heard when the phone's ringer and media are turned down. */
    private fun alarm() = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ALARM)
        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
        .build()

    fun channels(c: Context) {
        if (Build.VERSION.SDK_INT < 26) return
        val ring = NotificationChannel(RING, words(c).getString("ringChannel", "New orders"), NotificationManager.IMPORTANCE_HIGH)
        ring.setSound(sound(c), alarm())
        ring.enableVibration(true)
        ring.vibrationPattern = buzz
        ring.lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        manager(c).createNotificationChannel(ring)
        manager(c).createNotificationChannel(
            NotificationChannel(NEWS, words(c).getString("newsChannel", "Other updates"), NotificationManager.IMPORTANCE_DEFAULT))
    }

    /** One message from the server (contract/push.md), or the test from this phone. */
    fun show(c: Context, data: Map<String, String>) {
        val id = data["eventId"].orEmpty().ifEmpty { "test" }
        when (data["type"]) {
            "stop" -> {
                manager(c).cancel(id, RING_ID)
                manager(c).cancel(id, NEWS_ID)
            }
            "ring", "test" -> post(c, id, data, true)
            else -> post(c, id, data, false)
        }
    }

    private fun post(c: Context, id: String, data: Map<String, String>, ring: Boolean) {
        channels(c)
        val words = words(c)
        val kind = if (data["type"] == "test") "test" else data["kind"].orEmpty()
        val title = words.getString("title_$kind", null) ?: data["title"] ?: "Tyre It"
        val body = listOf(data["orderNumber"].orEmpty(), words.getString(if (ring) "open" else "openNews", null) ?: data["body"].orEmpty())
            .filter { it.isNotEmpty() }.joinToString(" · ")
        val intent = Intent(c, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            .putExtra("ring", ring)
            .putExtra("partId", data["partId"])
        val open = PendingIntent.getActivity(c, "$id$ring".hashCode(), intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        @Suppress("DEPRECATION")
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(c, if (ring) RING else NEWS) else Notification.Builder(c)
        b.setSmallIcon(R.drawable.ic_stat_tyre)
            .setColor(0xFFD32F2F.toInt())
            .setContentTitle(title)
            .setContentText(body)
            .setContentIntent(open)
            .setAutoCancel(true)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
        if (ring) {
            b.setCategory(Notification.CATEGORY_ALARM).setFullScreenIntent(open, true)
            if (Build.VERSION.SDK_INT >= 26) {
                // The server repeats every 30 seconds until answered; silence follows the last one.
                b.setTimeoutAfter(90_000)
            } else {
                @Suppress("DEPRECATION")
                b.setSound(sound(c), alarm()).setVibrate(buzz).setPriority(Notification.PRIORITY_MAX)
            }
        }
        val n = b.build()
        if (ring) n.flags = n.flags or Notification.FLAG_INSISTENT
        manager(c).notify(id, if (ring) RING_ID else NEWS_ID, n)
    }

    fun ringing(c: Context) = manager(c).activeNotifications.any { it.id == RING_ID }

    /** Silences every ring; the order is still waiting in the app. */
    fun quiet(c: Context) {
        for (n in manager(c).activeNotifications) if (n.id == RING_ID) manager(c).cancel(n.tag, n.id)
    }

    fun forget(c: Context) = manager(c).cancelAll()
}
