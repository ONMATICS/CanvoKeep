package com.example.chat_archive

import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FlutterFragmentActivity (not FlutterActivity) is required by local_auth.
class MainActivity : FlutterFragmentActivity() {
    private val channelName = "com.onmatics/privacy"

    // Fail closed until Dart reports the real state.
    private var lockEnabled = true
    private var locked = true
    private var inForeground = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        applySecureFlag()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "configure" -> {
                        lockEnabled = call.argument<Boolean>("lockEnabled") ?: true
                        locked = call.argument<Boolean>("locked") ?: true
                        applySecureFlag()
                        result.success(null)
                    }
                    // Backup is disabled in the manifest; nothing to do on Android.
                    "excludeFromBackup" -> result.success(null)
                    else -> result.notImplemented()
                }
            }
    }

    override fun onResume() {
        super.onResume()
        inForeground = true
        applySecureFlag()
    }

    override fun onPause() {
        // Flag is set before the system captures the recent-apps thumbnail.
        inForeground = false
        applySecureFlag()
        super.onPause()
    }

    /**
     * FLAG_SECURE blocks screenshots, screen recording and the recents preview.
     * It is on while the lock gate is closed, and whenever the app leaves the
     * foreground with app lock enabled.
     */
    private fun applySecureFlag() {
        val secure = lockEnabled && (locked || !inForeground)
        if (secure) {
            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
    }
}
