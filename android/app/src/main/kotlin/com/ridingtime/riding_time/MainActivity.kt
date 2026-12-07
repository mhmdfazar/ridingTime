package com.ridingtime.riding_time

import android.content.Context
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "riding_time/storage"
    private val prefsName = "riding_time_prefs"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                val prefs = applicationContext.getSharedPreferences(
                    prefsName,
                    Context.MODE_PRIVATE
                )
                when (call.method) {
                    "read" -> {
                        val key = call.argument<String>("key")
                        if (key == null) {
                            result.success(null)
                        } else {
                            result.success(prefs.getString(key, null))
                        }
                    }
                    "write" -> {
                        val key = call.argument<String>("key")
                        val value = call.argument<String>("value")
                        if (key != null && value != null) {
                            prefs.edit().putString(key, value).apply()
                        }
                        result.success(true)
                    }
                    "delete" -> {
                        val key = call.argument<String>("key")
                        if (key != null) {
                            prefs.edit().remove(key).apply()
                        }
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
