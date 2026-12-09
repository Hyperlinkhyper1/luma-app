package com.example.luma

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONException
import java.io.IOException

internal class EmergencyInfoChannel(private val activity: Activity) {
    private val store by lazy { EmergencyInfoStore(activity) }
    private val notifications by lazy { EmergencyInfoNotifications(activity) }
    private val handler = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = null
    private var permissionResult: MethodChannel.Result? = null

    fun attach(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, "luma/emergency_info").apply {
            setMethodCallHandler(::handle)
        }
    }

    fun detach() {
        permissionResult?.success(false)
        permissionResult = null
        channel?.setMethodCallHandler(null)
        channel = null
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) = reply(result) {
        when (call.method) {
            "load" -> result.success(status())
            "save" -> save(call, result)
            "disable" -> {
                store.save(store.load().copy(enabled = false))
                notifications.hide()
                result.success(null)
            }
            "requestNotifications" -> requestNotifications(result)
            "openNotificationSettings" -> {
                openNotificationSettings()
                result.success(null)
            }
            "openLockScreenSettings" -> {
                openLockScreenSettings()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun reply(result: MethodChannel.Result, action: () -> Unit) {
        try {
            action()
        } catch (_: IOException) {
            result.error("storage_error", "Unable to read or save the emergency info card.", null)
        } catch (_: JSONException) {
            result.error("storage_error", "Unable to read or save the emergency info card.", null)
        } catch (_: ActivityNotFoundException) {
            result.error("settings_unavailable", "Notification settings are unavailable.", null)
        }
    }

    private fun save(call: MethodCall, result: MethodChannel.Result) {
        val arguments = call.arguments as? Map<*, *>
        val values = arguments?.get("card") as? Map<*, *>
        val requested = arguments?.get("enabled") as? Boolean
        if (values == null || requested == null) {
            result.error("invalid_arguments", "Card and visibility are required.", null)
            return
        }
        val card = EmergencyInfoCard.fromMap(values)
        val state = EmergencyInfoState(card, requested && card.hasDetails && notifications.lockScreenSupported)
        store.save(state)
        if (state.enabled) notifications.show() else notifications.hide()

        if (state.enabled && notifications.areAllowed() && !notifications.isActive()) {
            // The notification service posts asynchronously.
            handler.postDelayed({
                reply(result) { result.success(status()) }
            }, 200)
        } else {
            result.success(status(state))
        }
    }

    private fun status(state: EmergencyInfoState = store.load()): Map<String, Any?> = mapOf(
        "card" to state.card.asMap(),
        "enabled" to (state.enabled && notifications.lockScreenSupported),
        "lockScreenSupported" to notifications.lockScreenSupported,
        "notificationsAllowed" to notifications.areAllowed(),
        "notificationActive" to (state.enabled && notifications.isActive()),
        "lockScreenNotificationsAllowed" to notifications.lockScreenAllowed(),
    )

    private fun requestNotifications(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success(notifications.areAllowed())
            return
        }
        if (permissionResult != null) {
            result.success(false)
            return
        }
        permissionResult = result
        activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST_CODE)
    }

    fun onRequestPermissionsResult(code: Int): Boolean {
        if (code != REQUEST_CODE) return false
        val result = permissionResult
        permissionResult = null
        result?.success(notifications.areAllowed())
        return true
    }

    private fun openNotificationSettings() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            try {
                val intent = if (notifications.hasChannelSettings()) {
                    Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                        .putExtra(Settings.EXTRA_CHANNEL_ID, EmergencyInfoNotifications.CHANNEL_ID)
                } else {
                    Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                }
                activity.startActivity(intent.putExtra(Settings.EXTRA_APP_PACKAGE, activity.packageName))
                return
            } catch (_: ActivityNotFoundException) {
            }
        }
        activity.startActivity(Intent(
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            Uri.fromParts("package", activity.packageName, null),
        ))
    }

    private fun openLockScreenSettings() {
        try {
            // AOSP and some manufacturers expose their device-wide notification page here.
            activity.startActivity(Intent("android.settings.NOTIFICATION_SETTINGS").apply {
                setPackage("com.android.settings")
            })
        } catch (_: ActivityNotFoundException) {
            activity.startActivity(Intent(Settings.ACTION_SECURITY_SETTINGS))
        }
    }

    private companion object {
        const val REQUEST_CODE = 4713
    }
}
