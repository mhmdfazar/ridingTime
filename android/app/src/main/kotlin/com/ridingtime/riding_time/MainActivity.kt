package com.ridingtime.riding_time

import android.content.Context
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File

class MainActivity : FlutterActivity() {
    private val channelName = "riding_time/storage"
    private val prefsName = "riding_time_prefs"
    private val backupFileName = "riding_time_db.json"

    private fun readBackupMap(): JSONObject {
        return try {
            val file = File(applicationContext.filesDir, backupFileName)
            if (!file.exists()) JSONObject() else JSONObject(file.readText(Charsets.UTF_8))
        } catch (_: Exception) {
            JSONObject()
        }
    }

    private fun writeBackupMap(json: JSONObject) {
        try {
            val tmpFile = File(applicationContext.filesDir, "$backupFileName.tmp")
            val targetFile = File(applicationContext.filesDir, backupFileName)
            tmpFile.writeText(json.toString(), Charsets.UTF_8)
            if (targetFile.exists()) {
                targetFile.delete()
            }
            tmpFile.renameTo(targetFile)
        } catch (_: Exception) {
            // SharedPreferences commit tetap menjadi penyimpanan utama.
        }
    }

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
                            var value = prefs.getString(key, null)
                            if (value.isNullOrEmpty()) {
                                val backup = readBackupMap()
                                if (backup.has(key) && !backup.isNull(key)) {
                                    value = backup.optString(key, null)
                                    if (!value.isNullOrEmpty()) {
                                        prefs.edit().putString(key, value).commit()
                                    }
                                }
                            }
                            result.success(value)
                        }
                    }
                    "write" -> {
                        val key = call.argument<String>("key")
                        val value = call.argument<String>("value")
                        if (key != null && value != null) {
                            // commit() sinkron langsung ke disk agar data tidak hilang saat APK langsung ditutup.
                            prefs.edit().putString(key, value).commit()
                            val backup = readBackupMap()
                            backup.put(key, value)
                            writeBackupMap(backup)
                        }
                        result.success(true)
                    }
                    "delete" -> {
                        val key = call.argument<String>("key")
                        if (key != null) {
                            prefs.edit().remove(key).commit()
                            val backup = readBackupMap()
                            backup.remove(key)
                            writeBackupMap(backup)
                        }
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
