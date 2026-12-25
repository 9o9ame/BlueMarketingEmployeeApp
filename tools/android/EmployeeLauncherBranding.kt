package com.bluemarketing.bluemarketing_employee

import android.content.ComponentName
import android.content.Context
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.ContentProvider
import android.content.ContentValues
import android.database.Cursor
import android.database.MatrixCursor
import android.graphics.BitmapFactory
import android.media.MediaMetadataRetriever
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import java.io.File
import java.io.FileNotFoundException
import java.security.MessageDigest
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

    private val media = EmployeeBrandingMediaStore(context)

    fun attach(engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, "smart_erp/branding_media")
            .setMethodCallHandler { call, result ->
                try {
                    val origin = call.argument<String>("origin")
                    when (call.method) {
                        "loadBrandingCache" -> result.success(media.load(requireNotNull(origin)))
                        "installBrandingAsset" -> result.success(media.install(
                            requireNotNull(origin),
                            requireNotNull(call.argument<String>("slot")),
                            requireNotNull(call.argument<String>("version")),
                            requireNotNull(call.argument<String>("mime")),
                            requireNotNull(call.argument<ByteArray>("bytes")),
                            call.argument<String>("channel_id")
                        ))
                        "resetBrandingAsset" -> {
                            media.reset(requireNotNull(origin), requireNotNull(call.argument<String>("slot")))
                            result.success(true)
                        }
                        else -> result.notImplemented()
                    }
                } catch (_: Exception) {
                    result.error("branding_media", "Branding media could not be verified or cached.", null)
                }
            }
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
        val uri = media.errorUri() ?: alternateTone() ?: return false
        val tone = RingtoneManager.getRingtone(context, uri) ?: return false
        tone.audioAttributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION_EVENT)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        if (Build.VERSION.SDK_INT >= 28) tone.isLooping = false
        errorTone = tone
        tone.play()
        soundHandler.postDelayed(stopError, if (media.errorUri() != null) 6000 else 1500)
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


/**
 * Public read-only ContentProvider for the admin-published (non-sensitive)
 * notification sounds. Using stable digest URIs lets Android's notification
 * process read them after this app is terminated or the phone reboots.
 * No profile data, local secrets, arbitrary paths or mutation are exposed.
 */
class EmployeeBrandingToneProvider : ContentProvider() {
    override fun onCreate() = true
    private fun soundFile(uri: Uri): File {
        val ctx = requireNotNull(context)
        if (uri.authority != "${ctx.packageName}.sde-branding" ||
            uri.pathSegments.size != 2 || uri.pathSegments[0] != "tones" ||
            uri.query != null || uri.fragment != null) throw FileNotFoundException()
        val digest = uri.pathSegments[1]
        if (!Regex("^[a-f0-9]{64}$").matches(digest)) throw FileNotFoundException()
        return EmployeeBrandingMediaStore.audioFile(ctx, digest) ?: throw FileNotFoundException()
    }
    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        if (mode != "r") throw FileNotFoundException("Read-only tone")
        return ParcelFileDescriptor.open(soundFile(uri), ParcelFileDescriptor.MODE_READ_ONLY)
    }
    override fun getType(uri: Uri): String? = try {
        if (soundFile(uri).extension == "ogg") "audio/ogg" else "audio/mpeg"
    } catch (_: Exception) { null }
    override fun query(uri: Uri, projection: Array<out String>?, selection: String?,
        selectionArgs: Array<out String>?, sortOrder: String?): Cursor {
        val file = soundFile(uri)
        val columns = projection ?: arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)
        return MatrixCursor(columns).apply {
            addRow(columns.map { when (it) {
                OpenableColumns.DISPLAY_NAME -> file.name
                OpenableColumns.SIZE -> file.length()
                else -> null
            } })
        }
    }
    override fun insert(uri: Uri, values: ContentValues?): Uri? = throw UnsupportedOperationException()
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?): Int =
        throw UnsupportedOperationException()
    override fun update(uri: Uri, values: ContentValues?, selection: String?,
        selectionArgs: Array<out String>?): Int = throw UnsupportedOperationException()
}

/**
 * The selected version is private app state; audio is read-only and public
 * because it is public branding. Each immutable version receives a native
 * channel ID. Preserve user-muted importance and explicit user sound choices
 * when migrating from the last channel. Never write over a channel URI's bytes.
 */
internal class EmployeeBrandingMediaStore(private val context: Context) {
    companion object {
        private val digest = Regex("^[a-f0-9]{64}$")
        private val slots = setOf("logo", "high", "medium", "normal", "error")
        private fun folder(context: Context) = File(context.noBackupFilesDir, "sde-branding")
        fun audioFile(context: Context, hash: String): File? {
            if (!digest.matches(hash)) return null
            return listOf(File(folder(context), "$hash.mp3"), File(folder(context), "$hash.ogg"))
                .firstOrNull { it.isFile && it.length() in 1..1048576 }
        }
        private fun sha(bytes: ByteArray) = MessageDigest.getInstance("SHA-256")
            .digest(bytes).joinToString("") { "%02x".format(it.toInt() and 0xff) }
    }

    private val directory = folder(context)
    private val prefs = context.getSharedPreferences("sde_branding_media", Context.MODE_PRIVATE)
    private val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
    private fun hash(slot: String): String? = prefs.getString(slot, null)?.takeIf { digest.matches(it) }
    private fun selectOrigin(origin: String) {
        val uri = Uri.parse(origin)
        require(uri.scheme == "https" && uri.host != null && uri.userInfo == null &&
            uri.query == null && uri.fragment == null && uri.path.isNullOrEmpty())
        if (prefs.getString("origin", null) != origin) {
            val edit = prefs.edit().putString("origin", origin)
            slots.forEach { edit.remove(it) }
            check(edit.commit())
        }
    }

    private fun uri(hash: String) =
        Uri.parse("content://${context.packageName}.sde-branding/tones/$hash")

    private fun channelId(slot: String, version: String) =
        "smart_developer_erp_priority_${slot}_${version.take(12)}"
    private fun baseChannel(slot: String) = "smart_developer_erp_priority_$slot"
    private fun channelReady(slot: String, version: String): Boolean =
        Build.VERSION.SDK_INT < 26 || manager.getNotificationChannel(channelId(slot, version)) != null

    private fun ensureChannel(slot: String, version: String, previous: String?) {
        if (Build.VERSION.SDK_INT < 26) return
        val id = channelId(slot, version)
        if (manager.getNotificationChannel(id) != null) return
        val old = previous?.let { manager.getNotificationChannel(channelId(slot, it)) }
            ?: manager.getNotificationChannel(baseChannel(slot))
        val defaultImportance = if (slot == "normal") NotificationManager.IMPORTANCE_DEFAULT
            else NotificationManager.IMPORTANCE_HIGH
        val label = when (slot) {
            "high" -> "High priority"
            "medium" -> "Medium priority"
            else -> "Normal updates"
        }
        val channel = NotificationChannel(id, "Smart ERP · $label",
            old?.importance ?: defaultImportance)
        channel.description = "Employee inbox notifications · $label"
        channel.lockscreenVisibility = android.app.Notification.VISIBILITY_PRIVATE
        channel.setShowBadge(old?.canShowBadge() ?: true)
        channel.enableVibration(old?.shouldVibrate() ?: true)
        channel.vibrationPattern = old?.vibrationPattern ?: when (slot) {
            "high" -> longArrayOf(0, 220, 130, 220, 130, 180)
            "medium" -> longArrayOf(0, 180, 120, 180)
            else -> null
        }
        // An explicit per-channel user choice (including silent) must win
        // over a changed admin tone. The new version still uses a new ID.
        val chosen = if (Build.VERSION.SDK_INT >= 30 && old?.hasUserSetSound() == true)
            old.sound else uri(version)
        channel.setSound(chosen, AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
        manager.createNotificationChannel(channel)
        check(manager.getNotificationChannel(id) != null)
    }

    private fun ready(slot: String, version: String): Map<String, String> =
        if (slot == "error" || slot == "logo") mapOf("version" to version)
        else mapOf(
            "version" to version,
            "channel_id" to channelId(slot, version),
            "uri" to uri(version).toString()
        )

    fun load(origin: String): Map<String, Any> {
        selectOrigin(origin)
        val state = mutableMapOf<String, Any>()
        hash("logo")?.let { hash ->
            val path = File(directory, "$hash.png")
            if (path.isFile && path.length() in 1..2097152) {
                val bytes = path.readBytes()
                if (sha(bytes) == hash) {
                    state["logo"] = bytes
                    state["logo_version"] = hash
                }
            }
        }
        for (slot in slots - "logo") {
            val version = hash(slot) ?: continue
            if (audioFile(context, version) == null) continue
            if (slot != "error") {
                ensureChannel(slot, version, version)
                if (!channelReady(slot, version)) continue
            }
            state[slot] = ready(slot, version)
        }
        return state
    }

    fun install(origin: String, slot: String, version: String, mime: String,
                bytes: ByteArray, suppliedChannel: String?): Map<String, String> {
        selectOrigin(origin)
        require(slot in slots && digest.matches(version) && sha(bytes) == version)
        val ext = if (slot == "logo") {
            require(mime == "image/png" && bytes.size in 1..2097152)
            val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)
            require(options.outMimeType == "image/png" &&
                options.outWidth in 1..2048 && options.outHeight in 1..2048)
            "png"
        } else {
            require(bytes.size in 1..1048576)
            when (mime) {
                "audio/mpeg" -> "mp3"
                "audio/ogg" -> "ogg"
                else -> throw IllegalArgumentException()
            }
        }
        if (slot !in setOf("logo", "error")) require(suppliedChannel == channelId(slot, version))
        else require(suppliedChannel == null)
        check(directory.isDirectory || directory.mkdirs())
        val target = File(directory, "$version.$ext")
        val old = hash(slot)
        if (!target.isFile) {
            val temp = File.createTempFile("upload-", ".$ext", directory)
            try {
                temp.writeBytes(bytes)
                if (slot != "logo") {
                    val sample = MediaMetadataRetriever()
                    try {
                        sample.setDataSource(temp.absolutePath)
                        val duration = sample.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull()
                        val hasAudio = sample.extractMetadata(MediaMetadataRetriever.METADATA_KEY_HAS_AUDIO)
                        require(hasAudio == "yes" && duration != null && duration in 1..10000)
                    } finally { sample.release() }
                }
                check(temp.renameTo(target))
            } finally { temp.delete() }
        } else {
            // A digest-named file is immutable; a corrupted file is never
            // advertised to the server as a ready channel.
            require(target.length() == bytes.size.toLong() && sha(target.readBytes()) == version)
        }
        if (slot !in setOf("logo", "error")) ensureChannel(slot, version, old)
        check(prefs.edit().putString(slot, version).commit())
        prune()
        return ready(slot, version)
    }

    fun reset(origin: String, slot: String) {
        selectOrigin(origin)
        require(slot in slots)
        check(prefs.edit().remove(slot).commit())
        prune()
    }

    fun errorUri() = hash("error")
        ?.takeIf { audioFile(context, it) != null }
        ?.let { uri(it) }

    /** Keep current assets and a bounded recent history for in-flight FCM.
     * Old channel settings remain user-owned; do not delete/reset them. */
    private fun prune() {
        val active = slots.mapNotNull { hash(it) }.toSet()
        directory.listFiles()?.filter {
            digest.matches(it.nameWithoutExtension) &&
                it.nameWithoutExtension !in active
        }?.sortedByDescending { it.lastModified() }?.drop(24)?.forEach { it.delete() }
    }
}
