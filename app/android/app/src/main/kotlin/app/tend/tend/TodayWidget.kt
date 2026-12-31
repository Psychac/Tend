package app.tend.tend

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.content.res.Configuration
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONObject

/// Today on the home screen (stack spike item 6), drawn like Today's tiles
/// (ItemTile in kit.dart): a white card with the item's tinted icon square
/// and a ring; done, the card fills with the item's colour and the ring
/// becomes a white disc with a tick. The app writes the rows as JSON under
/// "today" (today_widget.dart); this only draws them.
///
/// Tapping a due tile marks it done, as on Today, through the app's
/// background callback. A done tile, the header and the empty card open Tend.
class TodayWidget : HomeWidgetProvider() {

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
        val rowIds = intArrayOf(R.id.row0, R.id.row1, R.id.row2, R.id.row3, R.id.row4)
        val cardIds = intArrayOf(R.id.card0, R.id.card1, R.id.card2, R.id.card3, R.id.card4)
        val squareIds = intArrayOf(R.id.square0, R.id.square1, R.id.square2, R.id.square3, R.id.square4)
        val iconIds = intArrayOf(R.id.icon0, R.id.icon1, R.id.icon2, R.id.icon3, R.id.icon4)
        val nameIds = intArrayOf(R.id.name0, R.id.name1, R.id.name2, R.id.name3, R.id.name4)
        val metaIds = intArrayOf(R.id.meta0, R.id.meta1, R.id.meta2, R.id.meta3, R.id.meta4)
        val ringIds = intArrayOf(R.id.ring0, R.id.ring1, R.id.ring2, R.id.ring3, R.id.ring4)
        val tickIds = intArrayOf(R.id.tick0, R.id.tick1, R.id.tick2, R.id.tick3, R.id.tick4)
        val openApp = HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java)

        for (widgetId in appWidgetIds) {
            val v = RemoteViews(context.packageName, R.layout.today_widget)
            v.setOnClickPendingIntent(R.id.header, openApp)
            v.setOnClickPendingIntent(R.id.empty, openApp)
            v.setOnClickPendingIntent(R.id.more, openApp)
            v.setTextViewText(R.id.date, data.optString("date"))
            v.setTextViewText(R.id.count, data.optString("count"))

            for (i in 0 until 5) {
                if (i >= count) {
                    v.setViewVisibility(rowIds[i], View.GONE)
                    continue
                }
                val row = rows!!.getJSONObject(i)
                val done = row.optBoolean("done")
                // Each colour twice: for the phone's light and dark modes. Rows
                // written before dark mode have only the first.
                val hue = row.optInt("colour", Color.parseColor("#17786F"))
                val hueNight = row.optInt("colourNight", hue)
                val lineNight = row.optInt("lineNight", hue)
                val tint = row.optInt("tint", Color.WHITE)
                val tintNight = row.optInt("tintNight", tint)
                v.setViewVisibility(rowIds[i], View.VISIBLE)

                // The card: white, or the item's colour once done.
                v.paint(
                    context, cardIds[i], "setColorFilter",
                    if (done) hue else Color.WHITE,
                    if (done) hueNight else CARD_NIGHT,
                )
                // The icon square: the 10% tint, or white at 20% over the colour.
                v.paint(
                    context, squareIds[i], "setColorFilter",
                    if (done) blend(Color.WHITE, 0.2f, hue) else tint,
                    if (done) blend(Color.WHITE, 0.2f, hueNight) else tintNight,
                )
                val icon = context.resources.getIdentifier(
                    "widget_icon_${row.optString("icon")}",
                    "drawable",
                    context.packageName,
                )
                if (icon != 0) v.setImageViewResource(iconIds[i], icon)
                v.paint(
                    context, iconIds[i], "setColorFilter",
                    if (done) Color.WHITE else hue,
                    if (done) Color.WHITE else lineNight,
                )

                v.setTextViewText(nameIds[i], row.optString("name"))
                v.paint(
                    context, nameIds[i], "setTextColor",
                    if (done) Color.WHITE else INK,
                    if (done) Color.WHITE else INK_NIGHT,
                )
                v.setTextViewText(metaIds[i], row.optString("meta"))
                v.paint(
                    context, metaIds[i], "setTextColor",
                    if (done) WHITE_90 else SECONDARY,
                    if (done) WHITE_90 else SECONDARY_NIGHT,
                )

                // The ring: grey and empty, or a white disc with a tick.
                v.setImageViewResource(
                    ringIds[i],
                    if (done) R.drawable.widget_disc else R.drawable.widget_ring,
                )
                v.setViewVisibility(tickIds[i], if (done) View.VISIBLE else View.GONE)
                v.paint(context, tickIds[i], "setColorFilter", hue, hueNight)

                val name = row.optString("name")
                v.setContentDescription(rowIds[i], if (done) "$name, done" else "Mark done: $name")
                if (done) {
                    v.setOnClickPendingIntent(rowIds[i], openApp)
                } else {
                    val link = Uri.Builder().scheme("tend").authority("done")
                        .appendQueryParameter("item", row.optString("item"))
                    if (row.has("slot")) link.appendQueryParameter("slot", row.optString("slot"))
                    if (row.has("line")) link.appendQueryParameter("line", row.optString("line"))
                    if (row.has("on")) link.appendQueryParameter("on", row.optString("on"))
                    v.setOnClickPendingIntent(
                        rowIds[i],
                        HomeWidgetBackgroundIntent.getBroadcast(context, link.build()),
                    )
                }
            }

            if (count == 0) {
                v.setViewVisibility(R.id.empty, View.VISIBLE)
                v.setTextViewText(R.id.empty, data.optString("empty", "Open Tend to see what is due."))
            } else {
                v.setViewVisibility(R.id.empty, View.GONE)
            }
            val more = data.optString("more")
            v.setViewVisibility(R.id.more, if (more.isEmpty()) View.GONE else View.VISIBLE)
            v.setTextViewText(R.id.more, more)

            appWidgetManager.updateAppWidget(widgetId, v)
        }
    }

    private companion object {
        val INK = Color.parseColor("#17181C")
        val SECONDARY = Color.parseColor("#5F6068")
        val INK_NIGHT = Color.parseColor("#F1F0EC")
        val SECONDARY_NIGHT = Color.parseColor("#A9A8A3")
        val CARD_NIGHT = Color.parseColor("#222329")
        val WHITE_90 = Color.argb(230, 255, 255, 255)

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

        /// [top] at [alpha] over [bottom], made opaque.
        fun blend(top: Int, alpha: Float, bottom: Int): Int {
            fun ch(t: Int, b: Int) = (t * alpha + b * (1 - alpha)).toInt()
            return Color.rgb(
                ch(Color.red(top), Color.red(bottom)),
                ch(Color.green(top), Color.green(bottom)),
                ch(Color.blue(top), Color.blue(bottom)),
            )
        }
    }
}
