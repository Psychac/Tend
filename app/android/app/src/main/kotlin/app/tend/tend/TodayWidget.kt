package app.tend.tend

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONObject

/// Today on the home screen (stack spike item 6). The app writes the rows
/// as JSON under "today" (today_widget.dart); this only draws them. Done
/// sends a link to the app's background callback, which writes the entry
/// and sends the rows again.
class TodayWidget : HomeWidgetProvider() {
    private val rowIds = intArrayOf(R.id.row0, R.id.row1, R.id.row2, R.id.row3, R.id.row4)
    private val nameIds = intArrayOf(R.id.name0, R.id.name1, R.id.name2, R.id.name3, R.id.name4)
    private val lineIds = intArrayOf(R.id.line0, R.id.line1, R.id.line2, R.id.line3, R.id.line4)
    private val doneIds = intArrayOf(R.id.done0, R.id.done1, R.id.done2, R.id.done3, R.id.done4)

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

        for (widgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.today_widget)
            // Anywhere but a Done opens the app.
            views.setOnClickPendingIntent(
                R.id.widget_root,
                HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java),
            )

            for (i in rowIds.indices) {
                if (i >= count) {
                    views.setViewVisibility(rowIds[i], View.GONE)
                    continue
                }
                val row = rows!!.getJSONObject(i)
                views.setViewVisibility(rowIds[i], View.VISIBLE)
                views.setTextViewText(nameIds[i], row.optString("name"))
                val line = row.optString("line")
                views.setTextViewText(lineIds[i], line)
                views.setViewVisibility(lineIds[i], if (line.isEmpty()) View.GONE else View.VISIBLE)

                val link = Uri.Builder().scheme("tend").authority("done")
                    .appendQueryParameter("item", row.optString("item"))
                if (row.has("slot")) link.appendQueryParameter("slot", row.optString("slot"))
                views.setOnClickPendingIntent(
                    doneIds[i],
                    HomeWidgetBackgroundIntent.getBroadcast(context, link.build()),
                )
            }

            if (count == 0) {
                views.setViewVisibility(R.id.empty, View.VISIBLE)
                views.setTextViewText(
                    R.id.empty,
                    data.optString("empty", "Open Tend to see what is due"),
                )
            } else {
                views.setViewVisibility(R.id.empty, View.GONE)
            }

            val more = data.optInt("more", 0)
            views.setViewVisibility(R.id.more, if (more > 0) View.VISIBLE else View.GONE)
            views.setTextViewText(R.id.more, "and $more more in Tend")

            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}
