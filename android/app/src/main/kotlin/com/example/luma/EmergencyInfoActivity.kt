package com.example.luma

import android.app.Activity
import android.graphics.Typeface
import android.os.Build
import android.os.Bundle
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import org.json.JSONException
import java.io.IOException
import kotlin.math.roundToInt

class EmergencyInfoActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        title = getString(R.string.plugin_widget_name_emergency_info_card)
    }

    override fun onResume() {
        super.onResume()
        val state = try {
            EmergencyInfoStore(this).load()
        } catch (_: IOException) {
            null
        } catch (_: JSONException) {
            null
        }
        if (state == null || !state.enabled) {
            finish()
            return
        }
        render(state.card)
    }

    private fun render(card: EmergencyInfoCard) {
        val body = column().apply {
            setPadding(dp(24), dp(28), dp(24), dp(16))
            addView(text(title, 30f, heading = true))
            addField(R.string.emergency_info_allergies, card.allergies)
            addField(R.string.emergency_info_blood_type, card.bloodType)
            addField(R.string.emergency_info_medical_notes, card.medicalNotes)
            if (card.contacts.isNotEmpty()) {
                addHeading(R.string.emergency_info_contacts)
                for (contact in card.contacts) {
                    addView(text(contact.name, 18f), LinearLayout.LayoutParams(
                        MATCH_PARENT, WRAP_CONTENT,
                    ).apply { topMargin = dp(8) })
                    addView(text(contact.phone, 18f).apply {
                        textDirection = View.TEXT_DIRECTION_LTR
                    })
                }
            }
        }
        val scroll = ScrollView(this).apply { addView(body) }
        val close = Button(this).apply {
            setText(R.string.emergency_info_close)
            setOnClickListener { finish() }
        }
        setContentView(column().apply {
            fitsSystemWindows = true
            addView(scroll, LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f))
            addView(close, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply {
                marginStart = dp(24)
                marginEnd = dp(24)
                bottomMargin = dp(12)
            })
        })
    }

    private fun LinearLayout.addField(label: Int, value: String) {
        if (value.isBlank()) return
        addHeading(label)
        addView(text(value, 18f))
    }

    private fun LinearLayout.addHeading(label: Int) {
        addView(text(getString(label), 18f, heading = true), LinearLayout.LayoutParams(
            MATCH_PARENT, WRAP_CONTENT,
        ).apply {
            topMargin = dp(24)
            bottomMargin = dp(4)
        })
    }

    private fun column() = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }

    private fun text(value: CharSequence, size: Float, heading: Boolean = false) =
        TextView(this).apply {
            text = value
            textSize = size
            if (heading) {
                setTypeface(typeface, Typeface.BOLD)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) isAccessibilityHeading = true
            }
        }

    private fun dp(value: Int): Int = (value * resources.displayMetrics.density).roundToInt()
}
