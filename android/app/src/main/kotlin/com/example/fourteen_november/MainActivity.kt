package com.aryan_dev.fourteen_november

import android.os.Build
import org.json.JSONArray
import android.app.NotificationManager
import android.content.pm.PackageManager
import io.flutter.plugin.common.MethodChannel
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    private var permissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "fourteen_november/habit_reminders"
        ).setMethodCallHandler { call, result ->
            if (call.method != "replace") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val items = call.argument<List<Map<String, Any>>>("items").orEmpty()
            HabitAlarm.replace(this, JSONArray(items))
            val permission = "android.permission.POST_NOTIFICATIONS"
            if (Build.VERSION.SDK_INT >= 33 && call.argument<Boolean>("request") == true &&
                checkSelfPermission(permission) != PackageManager.PERMISSION_GRANTED
            ) {
                permissionResult = result
                requestPermissions(arrayOf(permission), 1411)
            } else {
                result.success(items.isEmpty() ||
                    getSystemService(NotificationManager::class.java).areNotificationsEnabled())
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int, permissions: Array<out String>, results: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, results)
        if (requestCode == 1411) {
            permissionResult?.success(results.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            permissionResult = null
        }
    }
}
