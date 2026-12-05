package app.tend.tend

import android.app.AlarmManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// The first-run checklist (tech spec section 8): what the phone can tell
/// about reminders arriving, and the settings pages that change it. Phone
/// makers move these pages; each step falls back to the app's info page.
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.tend/system")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "info" -> result.success(info())
                    "open" -> result.success(open(call.arguments as? String ?: ""))
                    else -> result.notImplemented()
                }
            }
    }

    private fun info(): Map<String, Any?> {
        val power = getSystemService(Context.POWER_SERVICE) as PowerManager
        val alarms = getSystemService(Context.ALARM_SERVICE) as AlarmManager
        return mapOf(
            "manufacturer" to Build.MANUFACTURER,
            "ignoringBattery" to power.isIgnoringBatteryOptimizations(packageName),
            "exactAlarms" to
                (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()),
        )
    }

    private fun open(step: String): Boolean {
        val pkg = Uri.parse("package:$packageName")
        val tries = when (step) {
            "autostart" -> listOf(
                Intent().setComponent(
                    ComponentName(
                        "com.miui.securitycenter",
                        "com.miui.permcenter.autostart.AutoStartManagementActivity",
                    ),
                ),
            )
            "battery" -> listOf(
                // HyperOS: Battery details for the app, with Battery saver's
                // "No restrictions" (found on the owner's phone, Android 16).
                Intent()
                    .setComponent(
                        ComponentName(
                            "com.miui.securitycenter",
                            "com.miui.powercenter.legacypowerrank.PowerDetailActivity",
                        ),
                    )
                    .putExtra("package_name", packageName)
                    .putExtra("package_label", "Tend"),
                // Older MIUI.
                Intent("miui.intent.action.HIDDENAPPS_CONFIG_ACTIVITY")
                    .setComponent(
                        ComponentName(
                            "com.miui.powerkeeper",
                            "com.miui.powerkeeper.ui.HiddenAppsConfigActivity",
                        ),
                    )
                    .putExtra("package_name", packageName)
                    .putExtra("package_label", "Tend"),
            )
            "notifications" -> listOf(
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, packageName),
            )
            "exactAlarms" ->
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    listOf(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, pkg))
                } else {
                    listOf()
                }
            else -> listOf()
        } + Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, pkg)

        for (intent in tries) {
            try {
                startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return true
            } catch (_: Exception) {
                // Not on this phone; try the next page.
            }
        }
        return false
    }
}
