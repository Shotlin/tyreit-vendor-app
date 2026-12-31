package com.tyreit.partner

import android.Manifest
import android.app.NotificationManager
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.view.WindowManager
import com.google.firebase.FirebaseApp
import com.google.firebase.crashlytics.FirebaseCrashlytics
import com.google.firebase.messaging.FirebaseMessaging
import com.google.mlkit.vision.codescanner.GmsBarcodeScanning
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** The app, and what only Android can do for it: ring, and check the settings that allow ringing. */
class MainActivity : FlutterActivity() {
    companion object {
        var channel: MethodChannel? = null
        var visible = false
    }

    /** The order a tapped or full-screen alert was about. */
    private var opened: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        Alerts.channels(this)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tyreit/phone").also { it.setMethodCallHandler(::on) }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        take(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        take(intent)
        channel?.invokeMethod("news", null)
    }

    override fun onStart() {
        super.onStart()
        visible = true
    }

    override fun onStop() {
        visible = false
        overLock(false)
        super.onStop()
    }

    /** A touch means the alert was seen. */
    override fun onUserInteraction() {
        super.onUserInteraction()
        Alerts.quiet(this)
    }

    private fun take(intent: Intent?) {
        if (intent == null) return
        if (intent.getBooleanExtra("ring", false)) overLock(true)
        intent.getStringExtra("partId")?.takeIf { it.isNotEmpty() }?.let { opened = it }
        intent.removeExtra("ring")
        intent.removeExtra("partId")
    }

    /** Shows over the lock screen only while an alert brought the app up. */
    private fun overLock(on: Boolean) {
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(on)
            setTurnScreenOn(on)
        } else {
            @Suppress("DEPRECATION")
            val flags = WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
            if (on) window.addFlags(flags) else window.clearFlags(flags)
        }
    }

    private fun on(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "status" -> result.success(status())
            "token" -> token(result)
            "opened" -> {
                result.success(opened)
                opened = null
            }
            "words" -> {
                val edit = Alerts.words(this).edit()
                (call.arguments as Map<*, *>).forEach { edit.putString("${it.key}", "${it.value}") }
                edit.apply()
                Alerts.channels(this)
                result.success(null)
            }
            "ask" -> {
                ask()
                result.success(null)
            }
            "open" -> {
                open(call.arguments as String)
                result.success(null)
            }
            "soon" -> {
                val app = applicationContext
                Handler(Looper.getMainLooper()).postDelayed({ Alerts.show(app, mapOf("type" to "test", "eventId" to "test")) }, 8000)
                result.success(null)
            }
            "ringing" -> result.success(Alerts.ringing(this))
            "crash" -> {
                report(call.argument<String>("error").orEmpty(), call.argument<String>("stack").orEmpty())
                result.success(null)
            }
            "forget" -> {
                Alerts.forget(this)
                result.success(null)
            }
            "awake" -> {
                if (call.arguments == true) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                result.success(null)
            }
            // Android's own scanner screen: no camera permission of ours, read on the phone.
            "scan" -> GmsBarcodeScanning.getClient(this).startScan()
                .addOnSuccessListener { result.success(it.rawValue) }
                .addOnCanceledListener { result.success(null) }
                .addOnFailureListener { result.success(null) }
            "read" -> read(call.arguments as String, result)
            else -> result.notImplemented()
        }
    }

    /** The words in a photo, read on the phone itself. */
    private fun read(path: String, result: MethodChannel.Result) {
        val image = try {
            InputImage.fromFilePath(this, Uri.fromFile(File(path)))
        } catch (e: Exception) {
            return result.success(null)
        }
        val reader = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        reader.process(image)
            .addOnSuccessListener { result.success(it.text) }
            .addOnFailureListener { result.success(null) }
            .addOnCompleteListener { reader.close() }
    }

    private fun status(): Map<String, Any> {
        val notes = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        val power = getSystemService(POWER_SERVICE) as PowerManager
        val audio = getSystemService(AUDIO_SERVICE) as AudioManager
        val channelOn = Build.VERSION.SDK_INT < 26 ||
            (notes.getNotificationChannel(Alerts.RING)?.importance ?: NotificationManager.IMPORTANCE_HIGH) >= NotificationManager.IMPORTANCE_HIGH
        return mapOf(
            "brand" to Build.MANUFACTURER,
            "model" to "${Build.MANUFACTURER} ${Build.MODEL}",
            "notifications" to (notes.areNotificationsEnabled() && channelOn),
            "fullScreen" to (Build.VERSION.SDK_INT < 34 || notes.canUseFullScreenIntent()),
            "battery" to power.isIgnoringBatteryOptimizations(packageName),
            "volume" to (audio.getStreamVolume(AudioManager.STREAM_ALARM) > 0),
            "push" to FirebaseApp.getApps(this).isNotEmpty(),
        )
    }

    /** A Dart error, with its lines as the stack so that like errors group together. */
    private fun report(error: String, stack: String) {
        if (FirebaseApp.getApps(this).isEmpty()) return
        val line = Regex("""#\d+\s+(.+) \((.+?):(\d+)(?::\d+)?\)""")
        val fault = Exception(error)
        fault.stackTrace = stack.lineSequence().mapNotNull { line.find(it) }
            .map { val (name, file, number) = it.destructured; StackTraceElement("Dart", name, file, number.toInt()) }
            .toList().toTypedArray()
        FirebaseCrashlytics.getInstance().recordException(fault)
    }

    /** Null until the app is built with the owner's Firebase file (SETUP.md). */
    private fun token(result: MethodChannel.Result) {
        if (FirebaseApp.getApps(this).isEmpty()) return result.success(null)
        FirebaseMessaging.getInstance().token.addOnCompleteListener { result.success(if (it.isSuccessful) it.result else null) }
    }

    /** Android's own question the first time; its settings page after that. */
    private fun ask() {
        val words = Alerts.words(this)
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED &&
            (!words.getBoolean("asked", false) || shouldShowRequestPermissionRationale(Manifest.permission.POST_NOTIFICATIONS))
        ) {
            words.edit().putBoolean("asked", true).apply()
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)
        } else {
            open("notifications")
        }
    }

    private fun open(page: String) {
        val own = Uri.parse("package:$packageName")
        val tries = when (page) {
            "notifications" -> if (Build.VERSION.SDK_INT >= 26) listOf(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)) else emptyList()
            "fullScreen" -> if (Build.VERSION.SDK_INT >= 34) listOf(Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, own)) else emptyList()
            "battery" -> listOf(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
            "sound" -> listOf(Intent(Settings.ACTION_SOUND_SETTINGS))
            "brand" -> starters.map { Intent().setComponent(ComponentName(it.first, it.second)) }
            else -> emptyList()
        } + Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, own)
        for (intent in tries) {
            try {
                startActivity(intent)
                return
            } catch (_: Exception) {
                // This phone does not have that page; try the next.
            }
        }
    }

    /** Where some makers hide the switch that lets an app start by itself. */
    private val starters = listOf(
        "com.miui.securitycenter" to "com.miui.permcenter.autostart.AutoStartManagementActivity",
        "com.coloros.safecenter" to "com.coloros.safecenter.permission.startup.StartupAppListActivity",
        "com.oplus.safecenter" to "com.oplus.safecenter.startupapp.view.StartupAppListActivity",
        "com.vivo.permissionmanager" to "com.vivo.permissionmanager.activity.BgStartUpManagerActivity",
        "com.oneplus.security" to "com.oneplus.security.chainlaunch.view.ChainLaunchAppListActivity",
        "com.huawei.systemmanager" to "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity",
    )
}
