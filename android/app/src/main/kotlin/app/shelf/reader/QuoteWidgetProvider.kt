package app.shelf.reader

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import org.json.JSONArray
import java.util.Calendar

/**
 * The 4×2 quote widget: one of the reader's saved quotes a day, on one of
 * the share card's gradients, with "Next" for another.
 *
 * The app sends the quotes (see [ShelfWidgetProvider.save]); the day's quote
 * is picked here from the date, so it changes at midnight even if Shelf has
 * not been opened.
 */
class QuoteWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        manager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (id in appWidgetIds) manager.updateAppWidget(id, views(context))
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == ACTION_NEXT) {
            val prefs = context.getSharedPreferences(STATE, Context.MODE_PRIVATE)
            prefs.edit().putInt("offset", prefs.getInt("offset", 0) + 1).apply()
            refresh(context)
        }
    }

    companion object {
        private const val DATA = "shelf_widget"
        private const val STATE = "shelf_quote_widget"
        private const val ACTION_NEXT = "app.shelf.reader.QUOTE_NEXT"

        private val backgrounds = intArrayOf(
            R.drawable.quote_widget_bg_dusk,
            R.drawable.quote_widget_bg_ocean,
            R.drawable.quote_widget_bg_sunset,
            R.drawable.quote_widget_bg_forest,
            R.drawable.quote_widget_bg_grape,
        )

        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, QuoteWidgetProvider::class.java)
            )
            for (id in ids) manager.updateAppWidget(id, views(context))
        }

        private fun views(context: Context): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.quote_widget)
            val quotes = try {
                JSONArray(
                    context.getSharedPreferences(DATA, Context.MODE_PRIVATE)
                        .getString("quotes", "[]") ?: "[]"
                )
            } catch (_: Exception) {
                JSONArray()
            }
            val offset = context.getSharedPreferences(STATE, Context.MODE_PRIVATE)
                .getInt("offset", 0)

            if (quotes.length() == 0) {
                views.setTextViewText(R.id.quote_text, "Save a line worth keeping")
                views.setTextViewText(
                    R.id.quote_source,
                    "Your quotes will show up here"
                )
                views.setInt(R.id.quote_root, "setBackgroundResource", backgrounds[0])
            } else {
                val day = Calendar.getInstance().let {
                    it.get(Calendar.YEAR) * 1000 + it.get(Calendar.DAY_OF_YEAR)
                }
                val index = Math.floorMod(day + offset, quotes.length())
                val quote = quotes.getJSONObject(index)
                views.setTextViewText(R.id.quote_text, quote.optString("text"))
                views.setTextViewText(R.id.quote_source, quote.optString("source"))
                views.setInt(
                    R.id.quote_root,
                    "setBackgroundResource",
                    backgrounds[Math.floorMod(index, backgrounds.size)]
                )
            }

            val open = PendingIntent.getActivity(
                context,
                1,
                Intent(context, MainActivity::class.java).apply {
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                },
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.quote_root, open)

            val next = PendingIntent.getBroadcast(
                context,
                2,
                Intent(context, QuoteWidgetProvider::class.java).setAction(ACTION_NEXT),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.quote_next, next)
            return views
        }
    }
}
