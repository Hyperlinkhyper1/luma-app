package com.example.luma

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.AtomicFile
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException

internal data class EmergencyContact(val name: String, val phone: String) {
    fun asMap() = mapOf("name" to name, "phone" to phone)
}

internal data class EmergencyInfoCard(
    val allergies: String = "",
    val bloodType: String = "",
    val medicalNotes: String = "",
    val contacts: List<EmergencyContact> = emptyList(),
) {
    val hasDetails: Boolean
        get() = allergies.isNotBlank() || bloodType.isNotBlank() || medicalNotes.isNotBlank() ||
            contacts.isNotEmpty()

    fun asMap() = mapOf(
        "allergies" to allergies,
        "bloodType" to bloodType,
        "medicalNotes" to medicalNotes,
        "contacts" to contacts.map { it.asMap() },
    )

    companion object {
        fun fromMap(values: Map<*, *>) = EmergencyInfoCard(
            allergies = values.stringValue("allergies"),
            bloodType = values.stringValue("bloodType"),
            medicalNotes = values.stringValue("medicalNotes"),
            contacts = (values["contacts"] as? List<*>).orEmpty().mapNotNull { item ->
                val contact = item as? Map<*, *> ?: return@mapNotNull null
                contactOf(contact.stringValue("name"), contact.stringValue("phone"))
            },
        )

        fun fromJson(values: JSONObject) = EmergencyInfoCard(
            allergies = values.optString("allergies"),
            bloodType = values.optString("bloodType"),
            medicalNotes = values.optString("medicalNotes"),
            contacts = readContacts(values.optJSONArray("contacts")),
        )

        private fun readContacts(values: JSONArray?): List<EmergencyContact> = buildList {
            if (values == null) return@buildList
            for (index in 0 until values.length()) {
                val contact = values.optJSONObject(index) ?: continue
                contactOf(contact.optString("name"), contact.optString("phone"))?.let(::add)
            }
        }

        private fun contactOf(name: String, phone: String): EmergencyContact? =
            if (name.isBlank() || phone.isBlank()) null else EmergencyContact(name, phone)

        private fun Map<*, *>.stringValue(key: String) = (get(key) as? String).orEmpty().trim()
    }
}

internal data class EmergencyInfoState(
    val card: EmergencyInfoCard = EmergencyInfoCard(),
    val enabled: Boolean = false,
)

internal class EmergencyInfoStore(context: Context) {
    private val file = AtomicFile(File(context.noBackupFilesDir, "emergency_info_card.json"))

    fun load(): EmergencyInfoState {
        val bytes = try {
            file.readFully()
        } catch (_: FileNotFoundException) {
            return EmergencyInfoState()
        }
        val json = JSONObject(bytes.toString(Charsets.UTF_8))
        val card = EmergencyInfoCard.fromJson(json.getJSONObject("card"))
        return EmergencyInfoState(card, json.optBoolean("enabled") && card.hasDetails)
    }

    fun save(state: EmergencyInfoState) {
        val json = JSONObject()
            .put("card", JSONObject(state.card.asMap()))
            .put("enabled", state.enabled)
        val output = file.startWrite()
        try {
            output.write(json.toString().toByteArray(Charsets.UTF_8))
            file.finishWrite(output)
        } catch (error: IOException) {
            file.failWrite(output)
            throw error
        }
    }
}

internal class EmergencyInfoNotifications(private val context: Context) {
    private val manager = context.getSystemService(NotificationManager::class.java)

    val lockScreenSupported: Boolean
        get() = Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q

    private val channel: NotificationChannel?
        get() = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.getNotificationChannel(CHANNEL_ID)
        } else {
            null
        }

    fun areAllowed(): Boolean = manager.areNotificationsEnabled() &&
        (Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            channel?.importance != NotificationManager.IMPORTANCE_NONE)

    fun lockScreenAllowed(): Boolean? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
        channel?.lockscreenVisibility == Notification.VISIBILITY_SECRET
    ) false else null

    fun hasChannelSettings(): Boolean = channel != null && manager.areNotificationsEnabled()

    fun isActive(): Boolean = manager.activeNotifications.any { it.id == NOTIFICATION_ID }

    fun show() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q || !areAllowed()) return

        val title = context.getString(R.string.plugin_widget_name_emergency_info_card)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_ID, title, NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = context.getString(R.string.emergency_info_channel_description)
                setSound(null, null)
                enableVibration(false)
                setShowBadge(false)
            },
        )
        val notification = Notification.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_emergency_info)
            .setContentTitle(title)
            .setContentText(context.getString(R.string.emergency_info_notification_text))
            .setContentIntent(cardPendingIntent(PendingIntent.FLAG_UPDATE_CURRENT))
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setCategory(Notification.CATEGORY_STATUS)
            .setLocalOnly(true)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .build()
        try {
            manager.notify(NOTIFICATION_ID, notification)
        } catch (_: SecurityException) {
            // Notification access may have changed since the permission check.
        }
    }

    fun hide() {
        manager.cancel(NOTIFICATION_ID)
        cardPendingIntent(PendingIntent.FLAG_NO_CREATE)?.cancel()
    }

    private fun cardPendingIntent(flag: Int): PendingIntent? = PendingIntent.getActivity(
        context,
        NOTIFICATION_ID,
        Intent(context, EmergencyInfoActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK
        },
        flag or PendingIntent.FLAG_IMMUTABLE,
    )

    companion object {
        const val CHANNEL_ID = "luma.emergency_info"
        private const val NOTIFICATION_ID = 58410
    }
}

class EmergencyInfoBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED &&
            intent.action != Intent.ACTION_MY_PACKAGE_REPLACED
        ) return
        val state = try {
            EmergencyInfoStore(context).load()
        } catch (_: IOException) {
            return
        } catch (_: JSONException) {
            return
        }
        if (state.enabled) EmergencyInfoNotifications(context).show()
    }
}
