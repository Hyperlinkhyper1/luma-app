package com.example.luma

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.Settings
import android.telephony.TelephonyCallback
import android.telephony.TelephonyDisplayInfo
import android.telephony.TelephonyManager
import android.util.Log
import android.webkit.WebView
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import org.json.JSONObject

class MainActivity : FlutterActivity() {

    private var pendingPermission: MethodChannel.Result? = null

    /** Waiting on the user in the system "All files access" screen, or in
     *  the legacy storage permission dialog on Android 10 and older. */
    private var pendingStorage: MethodChannel.Result? = null
    private var displayOverride = 0
    private var displayInfoCallback: Any? = null
    private var homeWidgetChannel: MethodChannel? = null
    private val plantCareChannel = PlantCareChannel(this)
    private val emergencyInfoChannel = EmergencyInfoChannel(this)

    /** A plugin to open once Dart asks, from a widget tap that started luma. */
    private var launchPlugin: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        keepWebSignInsApart()
        super.onCreate(savedInstanceState)
    }

    /** Every luma account on this device has a profile of its own (see
     *  luma_profiles.dart), and web pages must not keep the sign-ins of
     *  another one. Android only takes this before the first web view of the
     *  process, which is why luma restarts to change profile. */
    private fun keepWebSignInsApart() {
        if (webProfileSet || Build.VERSION.SDK_INT < Build.VERSION_CODES.P) return
        webProfileSet = true
        try {
            val file = File(filesDir, "luma_profiles.json")
            if (!file.exists()) return
            val json = JSONObject(file.readText())
            val profile = json.optString("next").ifEmpty { json.optString("active") }
            if (profile.isNotEmpty()) WebView.setDataDirectorySuffix(profile)
        } catch (e: Exception) {
            Log.w("luma", "Could not give the web views a folder of their own", e)
        }
    }

    private fun restart() {
        val start = packageManager.getLaunchIntentForPackage(packageName)?.component
        if (start != null) startActivity(Intent.makeRestartActivityTask(start))
        Runtime.getRuntime().exit(0)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "luma/restart")
            .setMethodCallHandler { _, _ -> restart() }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler(::handleCall)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, STORAGE_CHANNEL)
            .setMethodCallHandler(::handleStorageCall)
        homeWidgetChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, HOME_WIDGET_CHANNEL)
            .apply { setMethodCallHandler(::handleHomeWidgetCall) }
        emergencyInfoChannel.attach(flutterEngine.dartExecutor.binaryMessenger)
        plantCareChannel.attach(flutterEngine.dartExecutor.binaryMessenger)
        launchPlugin = takePluginId(intent)
        startDisplayInfoListener()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val pluginId = takePluginId(intent) ?: return
        val channel = homeWidgetChannel
        if (channel == null) launchPlugin = pluginId else channel.invokeMethod("openPlugin", pluginId)
    }

    /** The plugin a home-screen widget tap asked for, removed from the
     *  intent so a recreated activity doesn't open it a second time. */
    private fun takePluginId(intent: Intent?): String? {
        if (intent?.action != PluginWidgetProvider.ACTION_OPEN_PLUGIN) return null
        val pluginId = intent.getStringExtra(PluginWidgetProvider.EXTRA_PLUGIN_ID)
        intent.removeExtra(PluginWidgetProvider.EXTRA_PLUGIN_ID)
        return pluginId
    }

    private fun handleHomeWidgetCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "sync" -> {
                val entries = (call.arguments as? List<*>)?.filterIsInstance<Map<*, *>>().orEmpty()
                PluginWidgetStore.save(this, entries)
                PluginWidgetProvider.updateAll(this)
                result.success(null)
            }
            "canPin" -> result.success(PluginWidgetProvider.canPin(this))
            "pin" -> {
                val pluginId = call.arguments as? String
                result.success(pluginId != null && PluginWidgetProvider.requestPin(this, pluginId))
            }
            "pinnedShortcuts" -> result.success(PluginHomeShortcuts.pinned(this))
            "pinShortcut" -> {
                val id = call.argument<String>("id")
                val name = call.argument<String>("name")
                val png = call.argument<ByteArray>("png")
                result.success(
                    id != null && name != null && png != null &&
                        PluginHomeShortcuts.requestPin(this, id, name, png),
                )
            }
            "takeLaunchPlugin" -> {
                result.success(launchPlugin)
                launchPlugin = null
            }
            else -> result.notImplemented()
        }
    }

    override fun onResume() {
        super.onResume()
        // The All files access screen gives no result callback; coming back
        // from it is the answer.
        val result = pendingStorage ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            pendingStorage = null
            result.success(hasStorageAccess())
        }
    }

    private fun handleStorageCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "hasAccess" -> result.success(hasStorageAccess())
            "requestAccess" -> requestStorageAccess(result)
            else -> result.notImplemented()
        }
    }

    private fun hasStorageAccess(): Boolean =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Environment.isExternalStorageManager()
        } else {
            legacyStoragePermissions().all {
                checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED
            }
        }

    private fun legacyStoragePermissions() = arrayOf(
        Manifest.permission.READ_EXTERNAL_STORAGE,
        Manifest.permission.WRITE_EXTERNAL_STORAGE,
    )

    private fun requestStorageAccess(result: MethodChannel.Result) {
        if (hasStorageAccess()) {
            result.success(true)
            return
        }
        if (pendingStorage != null) {
            result.success(false)
            return
        }
        pendingStorage = result
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val appScreen = Intent(
                Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                Uri.parse("package:$packageName"),
            )
            try {
                startActivity(appScreen)
            } catch (_: Exception) {
                // Some builds only offer the list of all apps.
                try {
                    startActivity(Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION))
                } catch (_: Exception) {
                    pendingStorage = null
                    result.success(false)
                }
            }
        } else {
            requestPermissions(legacyStoragePermissions(), STORAGE_REQUEST_CODE)
        }
    }

    override fun onDestroy() {
        stopDisplayInfoListener()
        super.onDestroy()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        emergencyInfoChannel.detach()
        plantCareChannel.detach()
        super.cleanUpFlutterEngine(flutterEngine)
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        plantCareChannel.onActivityResult(requestCode, resultCode, data)
    }

    private fun handleCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "describe" -> result.success(describeNetwork())
            "hasPermissions" -> result.success(missingPermissions().isEmpty())
            "requestPermissions" -> requestNetworkPermissions(result)
            else -> result.notImplemented()
        }
    }

    private fun describeNetwork(): Map<String, Any?> {
        val manager = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
        val capabilities = manager?.activeNetwork?.let { manager.getNetworkCapabilities(it) }
        val transport = when {
            capabilities == null -> "offline"
            capabilities.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) -> "wifi"
            capabilities.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) -> "cellular"
            capabilities.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) -> "ethernet"
            capabilities.hasTransport(NetworkCapabilities.TRANSPORT_VPN) -> "vpn"
            else -> "unknown"
        }
        return mapOf(
            "transport" to transport,
            "ssid" to if (transport == "wifi") currentSsid() else null,
            "generation" to if (transport == "cellular") cellularGeneration() else null,
            "granted" to missingPermissions().isEmpty(),
        )
    }

    // getConnectionInfo() is deprecated from API 31 on, but its replacement
    // (NetworkCapabilities.getTransportInfo) needs a registered network
    // callback to reach the same SSID, and this path still works on every
    // supported release. Without the location / nearby-devices permission the
    // system hands back "<unknown ssid>" instead of throwing.
    @Suppress("DEPRECATION")
    private fun currentSsid(): String? = try {
        val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager
        val raw = wifi?.connectionInfo?.ssid?.trim('"')?.trim()
        if (raw.isNullOrEmpty() || raw.equals(UNKNOWN_SSID, ignoreCase = true)) null else raw
    } catch (_: SecurityException) {
        null
    }

    private fun cellularGeneration(): String? = try {
        val telephony = getSystemService(Context.TELEPHONY_SERVICE) as? TelephonyManager
        if (telephony == null) {
            null
        } else if (isFiveGOverride()) {
            // 5G non-standalone rides on an LTE data connection, so the data
            // network type still reports LTE while the phone shows "5G".
            "5G"
        } else {
            generationOf(telephony.dataNetworkType)
        }
    } catch (_: SecurityException) {
        null
    }

    @Suppress("DEPRECATION")
    private fun generationOf(networkType: Int): String? = when (networkType) {
        TelephonyManager.NETWORK_TYPE_GPRS,
        TelephonyManager.NETWORK_TYPE_EDGE,
        TelephonyManager.NETWORK_TYPE_CDMA,
        TelephonyManager.NETWORK_TYPE_1xRTT,
        TelephonyManager.NETWORK_TYPE_IDEN,
        TelephonyManager.NETWORK_TYPE_GSM -> "2G"

        TelephonyManager.NETWORK_TYPE_UMTS,
        TelephonyManager.NETWORK_TYPE_EVDO_0,
        TelephonyManager.NETWORK_TYPE_EVDO_A,
        TelephonyManager.NETWORK_TYPE_EVDO_B,
        TelephonyManager.NETWORK_TYPE_HSDPA,
        TelephonyManager.NETWORK_TYPE_HSUPA,
        TelephonyManager.NETWORK_TYPE_HSPA,
        TelephonyManager.NETWORK_TYPE_HSPAP,
        TelephonyManager.NETWORK_TYPE_EHRPD,
        TelephonyManager.NETWORK_TYPE_TD_SCDMA -> "3G"

        TelephonyManager.NETWORK_TYPE_LTE,
        TelephonyManager.NETWORK_TYPE_IWLAN -> "4G"

        TelephonyManager.NETWORK_TYPE_NR -> "5G"

        else -> null
    }

    private fun isFiveGOverride(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return false
        return displayOverride >= TelephonyDisplayInfo.OVERRIDE_NETWORK_TYPE_NR_NSA
    }

    private fun startDisplayInfoListener() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        if (displayInfoCallback != null) return
        if (checkSelfPermission(Manifest.permission.READ_PHONE_STATE) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        try {
            val telephony =
                getSystemService(Context.TELEPHONY_SERVICE) as? TelephonyManager ?: return
            val callback = DisplayInfoCallback()
            telephony.registerTelephonyCallback(mainExecutor, callback)
            displayInfoCallback = callback
        } catch (_: SecurityException) {
        }
    }

    private fun stopDisplayInfoListener() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        val callback = displayInfoCallback as? TelephonyCallback ?: return
        displayInfoCallback = null
        try {
            val telephony =
                getSystemService(Context.TELEPHONY_SERVICE) as? TelephonyManager ?: return
            telephony.unregisterTelephonyCallback(callback)
        } catch (_: SecurityException) {
        }
    }

    private fun requiredPermissions(): List<String> = buildList {
        add(Manifest.permission.READ_PHONE_STATE)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            add(Manifest.permission.NEARBY_WIFI_DEVICES)
        } else {
            add(Manifest.permission.ACCESS_FINE_LOCATION)
        }
    }

    private fun missingPermissions(): List<String> = requiredPermissions().filter {
        checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED
    }

    private fun requestNetworkPermissions(result: MethodChannel.Result) {
        val missing = missingPermissions()
        if (missing.isEmpty()) {
            result.success(true)
            return
        }
        if (pendingPermission != null) {
            result.success(false)
            return
        }
        pendingPermission = result
        requestPermissions(missing.toTypedArray(), PERMISSION_REQUEST_CODE)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (plantCareChannel.onRequestPermissionsResult(requestCode, grantResults)) return
        if (emergencyInfoChannel.onRequestPermissionsResult(requestCode)) return
        if (requestCode == STORAGE_REQUEST_CODE) {
            val storage = pendingStorage
            pendingStorage = null
            storage?.success(hasStorageAccess())
            return
        }
        if (requestCode != PERMISSION_REQUEST_CODE) return
        val result = pendingPermission
        pendingPermission = null
        startDisplayInfoListener()
        result?.success(missingPermissions().isEmpty())
    }

    private inner class DisplayInfoCallback :
        TelephonyCallback(), TelephonyCallback.DisplayInfoListener {
        override fun onDisplayInfoChanged(telephonyDisplayInfo: TelephonyDisplayInfo) {
            displayOverride = telephonyDisplayInfo.overrideNetworkType
        }
    }

    private companion object {
        private var webProfileSet = false

        const val CHANNEL = "luma/network_details"
        const val PERMISSION_REQUEST_CODE = 4711
        const val STORAGE_REQUEST_CODE = 4712
        const val STORAGE_CHANNEL = "luma/storage_access"
        const val HOME_WIDGET_CHANNEL = "luma/home_widgets"
        const val UNKNOWN_SSID = "<unknown ssid>"
    }
}
