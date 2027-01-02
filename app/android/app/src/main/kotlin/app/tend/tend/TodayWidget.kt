package app.tend.tend

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.content.res.Configuration
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONObject

/// Today on the home screen (stack spike item 6), drawn like Today: the day
/// in a line over its bar, then a row per thing. The app writes what to show
/// as JSON under "today" (today_widget.dart); this only draws it.
///
/// The circle marks a thing done, as on Today, through the app's background
/// callback. Everything else opens Tend.
class TodayWidget : HomeWidgetProvider() {

    /// Made bigger or smaller: as many rows as fit.
    override fun onAppWidgetOptionsChanged(
        context: Context,
        manager: AppWidgetManager,
        widgetId: Int,
        options: Bundle,
    ) {
        super.onAppWidgetOptionsChanged(context, manager, widgetId, options)
        onUpdate(context, manager, intArrayOf(widgetId))
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val data = try {
            JSONObject(widgetData.getString("today", null) ?: "{}")
        } catch (_: Exception) {
            JSONObject()
        }
        val rows = data.optJSONArray("rows")
        val count = rows?.length() ?: 0
        val of = data.optInt("of")
        val done = data.optInt("done")
        val settled = of > 0 && done >= of
        val openApp = HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java)

        for (widgetId in appWidgetIds) {
            val v = RemoteViews(context.packageName, R.layout.today_widget)
            v.setOnClickPendingIntent(R.id.widget_root, openApp)
            v.setTextViewText(R.id.title, titleNow(data))
            v.setInt(
                R.id.header, "setBackgroundResource",
                if (settled) R.drawable.widget_head_done else R.drawable.widget_head,
            )
            v.setTextColor(
                R.id.title,
                context.getColor(if (settled) R.color.on_header_done else R.color.on_header),
            )
            v.setViewVisibility(R.id.bar, if (of == 0 || settled) View.GONE else View.VISIBLE)
            v.setProgressBar(R.id.bar, of.coerceAtLeast(1), done, false)

            val shown = minOf(count, rowsThatFit(appWidgetManager, widgetId))
            for (i in 0 until 5) {
                if (i >= shown) {
                    v.setViewVisibility(ROWS[i], View.GONE)
                    continue
                }
                v.setViewVisibility(ROWS[i], View.VISIBLE)
                v.drawRow(context, i, rows!!.getJSONObject(i))
            }

            val more = data.optInt("total", count) - shown
            val foot = when {
                more > 0 -> "$more more in Tend"
                count == 0 -> data.optString("next", "Open Tend to see what is due.")
                else -> ""
            }
            v.setViewVisibility(R.id.foot, if (foot.isEmpty()) View.GONE else View.VISIBLE)
            v.setTextViewText(R.id.foot, foot)

            appWidgetManager.updateAppWidget(widgetId, v)
        }
    }

    /// What the day says now: the last of the lines Tend wrote ahead whose
    /// time has come, so "2 later" turns into "2 now" without the app.
    private fun titleNow(data: JSONObject): String {
        val heads = data.optJSONArray("heads") ?: return "Today"
        var title = "Today"
        for (i in 0 until heads.length()) {
            val head = heads.getJSONObject(i)
            if (i == 0 || head.optLong("at") <= System.currentTimeMillis()) {
                title = head.optString("title", title)
            }
        }
        return title
    }

    private fun rowsThatFit(manager: AppWidgetManager, widgetId: Int): Int {
        val height = manager.getAppWidgetOptions(widgetId)
            .getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT)
        // Some home screens do not say.
        return if (height <= 0) 4 else ((height - HEAD_DP - FOOT_DP) / ROW_DP).coerceIn(1, 5)
    }

    private fun RemoteViews.drawRow(context: Context, i: Int, row: JSONObject) {
        val name = row.optString("name")
        val done = row.optBoolean("done")
        val counted = row.optBoolean("count")
        // Each colour twice: for the phone's light and dark modes.
        val hue = row.optInt("colour", Color.GRAY)
        val tint = row.optInt("tint", Color.WHITE)
        paint(context, SQUARES[i], "setColorFilter", tint, row.optInt("tintNight", tint))
        paint(context, ICONS[i], "setColorFilter", hue, row.optInt("lineNight", hue))
        val icon = context.resources.getIdentifier(
            "widget_icon_${row.optString("icon")}",
            "drawable",
            context.packageName,
        )
        if (icon != 0) setImageViewResource(ICONS[i], icon)
        setTextViewText(NAMES[i], name)
        setTextViewText(METAS[i], row.optString("meta"))

        setImageViewResource(RINGS[i], if (done) R.drawable.widget_disc else R.drawable.widget_ring)
        setViewVisibility(TICKS[i], if (done || counted) View.VISIBLE else View.GONE)
        setImageViewResource(TICKS[i], if (done) R.drawable.widget_tick else R.drawable.widget_plus)

        if (done) {
            setContentDescription(CIRCLES[i], "$name, done")
            return
        }
        setContentDescription(CIRCLES[i], if (counted) "Add one to $name" else "Mark done: $name")
        val link = Uri.Builder().scheme("tend").authority("done")
            .appendQueryParameter("item", row.optString("item"))
        if (row.has("slot")) link.appendQueryParameter("slot", row.optString("slot"))
        if (row.has("line")) link.appendQueryParameter("line", row.optString("line"))
        if (row.has("on")) link.appendQueryParameter("on", row.optString("on"))
        setOnClickPendingIntent(
            CIRCLES[i],
            HomeWidgetBackgroundIntent.getBroadcast(context, link.build()),
        )
    }

    private companion object {
        // As in today_widget.xml.
        const val HEAD_DP = 68
        const val ROW_DP = 56
        const val FOOT_DP = 42

        val ROWS = intArrayOf(R.id.row0, R.id.row1, R.id.row2, R.id.row3, R.id.row4)
        val SQUARES = intArrayOf(R.id.square0, R.id.square1, R.id.square2, R.id.square3, R.id.square4)
        val ICONS = intArrayOf(R.id.icon0, R.id.icon1, R.id.icon2, R.id.icon3, R.id.icon4)
        val NAMES = intArrayOf(R.id.name0, R.id.name1, R.id.name2, R.id.name3, R.id.name4)
        val METAS = intArrayOf(R.id.meta0, R.id.meta1, R.id.meta2, R.id.meta3, R.id.meta4)
        val CIRCLES = intArrayOf(R.id.circle0, R.id.circle1, R.id.circle2, R.id.circle3, R.id.circle4)
        val RINGS = intArrayOf(R.id.ring0, R.id.ring1, R.id.ring2, R.id.ring3, R.id.ring4)
        val TICKS = intArrayOf(R.id.tick0, R.id.tick1, R.id.tick2, R.id.tick3, R.id.tick4)

        /// Gives the view both colours, so the home screen changes with the
        /// phone by itself. Before Android 12 a widget can hold only one: the
        /// mode it is drawn in, until the app next updates it.
        fun RemoteViews.paint(context: Context, id: Int, method: String, day: Int, night: Int) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                setColorInt(id, method, day, night)
                return
            }
            val mode = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
            setInt(id, method, if (mode == Configuration.UI_MODE_NIGHT_YES) night else day)
        }
    }
}
