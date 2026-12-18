package PACKAGE_NAME

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.widget.RemoteViews
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

/**
 * Home screen widget. Shows only counts and dates, never anything written:
 * whether today is sealed, days in a row, and when the next memory opens.
 * The app saves those three values; the widget works out "today" itself,
 * so it stays right after midnight without the app running.
 */
class OneLineWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) manager.updateAppWidget(id, views(context))
    }

    companion object {
        const val PREFS = "one_line_widget"

        fun save(context: Context, lastSealedDay: String, streak: Int, nextUnlockDay: String) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putString("last_sealed_day", lastSealedDay)
                .putInt("streak", streak)
                .putString("next_unlock_day", nextUnlockDay)
                .apply()
            refreshAll(context)
        }

        fun refreshAll(context: Context) {
            val m = AppWidgetManager.getInstance(context)
            val ids = m.getAppWidgetIds(ComponentName(context, OneLineWidget::class.java))
            for (id in ids) m.updateAppWidget(id, views(context))
        }

        private val dayFmt = SimpleDateFormat("yyyy-MM-dd", Locale.US)

        private fun daysFromToday(day: String): Int? = try {
            val target = dayFmt.parse(day) ?: null
            val today = dayFmt.parse(dayFmt.format(Date()))
            if (target == null || today == null) null
            else Math.round((target.time - today.time) / 86_400_000.0).toInt()
        } catch (e: Exception) {
            null
        }

        fun views(context: Context): RemoteViews {
            val p = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val last = p.getString("last_sealed_day", "") ?: ""
            val sinceLast = if (last.isEmpty()) null else daysFromToday(last)
            val sealedToday = sinceLast == 0
            // Streak still counts if the last seal was today or yesterday.
            val streak = if (sinceLast == 0 || sinceLast == -1) p.getInt("streak", 0) else 0
            val next = daysFromToday(p.getString("next_unlock_day", "") ?: "")

            val parts = mutableListOf<String>()
            if (!sealedToday) parts.add("Tap to write")
            if (streak > 1) parts.add("$streak days with you")
            when {
                next == null || next < 0 -> {}
                next == 0 -> parts.add("a memory opens today")
                next == 1 -> parts.add("next memory opens tomorrow")
                else -> parts.add("next memory opens in $next days")
            }

            val v = RemoteViews(context.packageName, R.layout.widget_one_line)
            v.setTextViewText(R.id.widget_title, if (sealedToday) "Today is sealed" else "One line for today?")
            v.setTextViewText(R.id.widget_subtitle, parts.joinToString(" · ").replaceFirstChar { it.uppercase() })
            context.packageManager.getLaunchIntentForPackage(context.packageName)?.let { launch ->
                val pi = PendingIntent.getActivity(
                    context, 0, launch,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
                v.setOnClickPendingIntent(R.id.widget_root, pi)
            }
            return v
        }
    }
}
