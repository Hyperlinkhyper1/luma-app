package com.example.luma

import android.content.Context
import android.content.Intent
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Rect
import android.graphics.drawable.Icon
import android.os.Build

/**
 * Icons on the home screen that open luma on one plugin, like an app of its
 * own. The launcher places and removes them; an app can only ask.
 */
internal object PluginHomeShortcuts {
    private const val PREFIX = "plugin:"
    private const val BACKGROUND = 0xFF37304A.toInt()

    /** An adaptive icon is 108 wide, of which the launcher shows the middle 72. */
    private const val ICON_SIZE = 432
    private const val ICON_MARGIN = 72

    fun pinned(context: Context): List<String> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return emptyList()
        val manager = context.getSystemService(ShortcutManager::class.java) ?: return emptyList()
        return manager.pinnedShortcuts
            .map { it.id }
            .filter { it.startsWith(PREFIX) }
            .map { it.removePrefix(PREFIX) }
    }

    fun requestPin(context: Context, pluginId: String, name: String, png: ByteArray): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        val manager = context.getSystemService(ShortcutManager::class.java) ?: return false
        if (!manager.isRequestPinShortcutSupported) return false
        val picture = BitmapFactory.decodeByteArray(png, 0, png.size) ?: return false
        val icon = Bitmap.createBitmap(ICON_SIZE, ICON_SIZE, Bitmap.Config.ARGB_8888)
        Canvas(icon).apply {
            drawColor(BACKGROUND)
            val end = ICON_SIZE - ICON_MARGIN
            drawBitmap(picture, null, Rect(ICON_MARGIN, ICON_MARGIN, end, end), null)
        }
        val open = Intent(context, MainActivity::class.java)
            .setAction(PluginWidgetProvider.ACTION_OPEN_PLUGIN)
            .putExtra(PluginWidgetProvider.EXTRA_PLUGIN_ID, pluginId)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val shortcut = ShortcutInfo.Builder(context, PREFIX + pluginId)
            .setShortLabel(name)
            .setIcon(Icon.createWithAdaptiveBitmap(icon))
            .setIntent(open)
            .build()
        return manager.requestPinShortcut(shortcut, null)
    }
}
