package com.bluemarketing.bluemarketing_employee

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.provider.Settings
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.Ringtone
import android.media.RingtoneManager
import android.net.Uri
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * A single real activity backed by four immutable launcher aliases. Component
 * states live in Android PackageManager, not in the Flutter authentication
 * vault. All calls run on the platform main thread and never finish/restart
 * MainActivity or touch application/session data.
 */
internal class EmployeeLauncherBranding(private val context: Context) {
    private val pm = context.packageManager
    private val namespace = MainActivity::class.java.name.substringBeforeLast('.')
    private val aliases = linkedMapOf(
        "default" to ComponentName(context.packageName, "$namespace.LauncherDefault"),
        "erp_dashboard" to ComponentName(context.packageName, "$namespace.LauncherErpDashboard"),
        "smart_buildings" to ComponentName(context.packageName, "$namespace.LauncherSmartBuildings"),
        "erp_network" to ComponentName(context.packageName, "$namespace.LauncherErpNetwork"),
    )
    private val prefs = context.getSharedPreferences("sde_launcher", Context.MODE_PRIVATE)

    fun attach(engine: FlutterEngine) {
        // Repair any duplicate aliases left by an interrupted older-platform
        // transition. A normal startup is a no-op (no unnecessary broadcasts).
        try {
            val enabled = enabledIcons()
            if (enabled.size != 1) {
                val previous = prefs.getString("selected", "default")
                applyIcon(previous?.takeIf { it in enabled } ?: enabled.firstOrNull() ?: "default")
            }
        } catch (_: Exception) {
            // A missing/custom manifest must not prevent Flutter startup.
        }
        MethodChannel(engine.dartExecutor.binaryMessenger, "smart_erp/launcher_branding")
            .setMethodCallHandler { call, result ->
                if (call.method != "applyLauncherIcon") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val icon = call.arguments as? String
                if (icon == null || icon !in aliases) {
                    result.error("invalid_icon", "Unknown bundled launcher icon.", null)
                    return@setMethodCallHandler
                }
                try {
                    applyIcon(icon)
                    result.success(true)
                } catch (_: Exception) {
                    result.error("launcher_switch_failed", "Launcher selection could not be applied.", null)
                }
            }
        MethodChannel(engine.dartExecutor.binaryMessenger, "smart_erp/employee_feedback")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "playError" -> {
                        try { result.success(playError()) }
                        catch (_: Exception) { result.success(false) }
                    }
                    "notificationTones" -> result.success(notificationTones())
                    "openNotificationSettings" -> {
                        try {
                            val intent = if (Build.VERSION.SDK_INT >= 26) {
                                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                    .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                            } else {
                                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                                    .setData(Uri.parse("package:${context.packageName}"))
                            }
                            context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                            result.success(true)
                        } catch (_: Exception) { result.success(false) }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    // Existing handset tones only: error feedback must be distinguishable
    // from the default notification tone, not an artificial click/beep.
    // Keep sound finite, stop previous errors and respect silent/vibrate/DND.
    private val soundHandler = Handler(Looper.getMainLooper())
    private var errorTone: Ringtone? = null
    private val stopError = Runnable {
        try { errorTone?.stop() } catch (_: Exception) {}
        errorTone = null
    }

    private fun internalTones(): List<Uri> {
        val manager = RingtoneManager(context)
        manager.setType(RingtoneManager.TYPE_NOTIFICATION)
        val normal = RingtoneManager.getActualDefaultRingtoneUri(context, RingtoneManager.TYPE_NOTIFICATION)
        val tones = mutableListOf<Uri>()
        try {
            val cursor = manager.cursor
            for (i in 0 until cursor.count) {
                val uri = manager.getRingtoneUri(i)
                // Never pick arbitrary user/external audio or music. Only OS
                // notification sounds from the built-in MediaStore volume.
                if (uri != null && uri != normal &&
                    uri.toString().startsWith("content://media/internal/audio/media/") &&
                    uri !in tones) tones.add(uri)
            }
            cursor.close()
        } catch (_: Exception) {}
        return tones
    }

    private fun notificationTones(): Map<String, String> {
        val normal = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION).toString()
        val choices = internalTones()
        return mapOf(
            "normal" to normal,
            "medium" to (choices.getOrNull(0)?.toString() ?: normal),
            "high" to (choices.getOrNull(1)?.toString() ?: normal),
        )
    }

    private fun alternateTone(): Uri? {
        // Reserve a third internal tone for an error; fallback to the default
        // notification tone with distinct haptic feedback, never user music.
        val tones = internalTones()
        return tones.getOrNull(2) ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
    }

    private fun playError(): Boolean {
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        if (audio.ringerMode != AudioManager.RINGER_MODE_NORMAL ||
            audio.getStreamVolume(AudioManager.STREAM_NOTIFICATION) == 0) return true
        soundHandler.removeCallbacks(stopError)
        stopError.run()
        val uri = alternateTone() ?: return false
        val tone = RingtoneManager.getRingtone(context, uri) ?: return false
        tone.audioAttributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION_EVENT)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        if (Build.VERSION.SDK_INT >= 28) tone.isLooping = false
        errorTone = tone
        tone.play()
        soundHandler.postDelayed(stopError, 1500)
        return true
    }

    private fun enabledIcons(): Set<String> = aliases.filter { (key, component) ->
        when (pm.getComponentEnabledSetting(component)) {
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
            PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> key == "default"
            else -> false
        }
    }.keys

    @Suppress("DEPRECATION")
    private fun validateManifest() {
        // Before changing ANY component, ensure that all aliases exist and
        // point to the expected activity, including the currently disabled ones.
        for (component in aliases.values) {
            val info = pm.getActivityInfo(component, PackageManager.MATCH_DISABLED_COMPONENTS)
            check(info.targetActivity == MainActivity::class.java.name)
        }
    }

    private fun applyIcon(icon: String) {
        val target = requireNotNull(aliases[icon])
        validateManifest()
        val before = enabledIcons()
        if (before.size == 1 && icon in before) return
        val prior = before.firstOrNull { it == prefs.getString("selected", null) }
            ?: before.firstOrNull() ?: "default"
        val flags = PackageManager.DONT_KILL_APP
        try {
            if (Build.VERSION.SDK_INT >= 33) {
                // Android 13+ offers atomic multi-component state changes.
                val changes = aliases.map { (key, component) ->
                    PackageManager.ComponentEnabledSetting(
                        component,
                        if (key == icon) PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                        else PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                        flags,
                    )
                }
                pm.setComponentEnabledSettings(changes)
            } else {
                // Older devices: never disable the previously usable icon
                // until the replacement is enabled. A short duplicate is
                // preferable to losing the only launchable component.
                pm.setComponentEnabledSetting(target, PackageManager.COMPONENT_ENABLED_STATE_ENABLED, flags)
                for ((key, component) in aliases) {
                    if (key != icon && key in enabledIcons()) {
                        pm.setComponentEnabledSetting(component, PackageManager.COMPONENT_ENABLED_STATE_DISABLED, flags)
                    }
                }
            }
            check(enabledIcons() == setOf(icon))
            prefs.edit().putString("selected", icon).apply()
        } catch (failure: Exception) {
            // The replacement is always enabled first, or atomic on API33+.
            // Best-effort recovery to the previously usable icon on OEM errors.
            try {
                pm.setComponentEnabledSetting(requireNotNull(aliases[prior]), PackageManager.COMPONENT_ENABLED_STATE_ENABLED, flags)
                for ((key, component) in aliases) {
                    if (key != prior && key in enabledIcons()) {
                        pm.setComponentEnabledSetting(component, PackageManager.COMPONENT_ENABLED_STATE_DISABLED, flags)
                    }
                }
            } catch (_: Exception) {
                // Leave any enabled alias rather than disabling all of them.
            }
            throw failure
        }
    }
}
