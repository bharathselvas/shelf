package app.shelf.reader

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews

/**
 * The 4×2 home-screen widget: the book being read, its progress, today's
 * minutes against the goal and the streak.
 *
 * It reads a small snapshot the app writes whenever the library changes
 * (see [ShelfWidgetProvider.save]); the widget never opens the database, so
 * it costs nothing to draw and can never see half-written data.
 */
class ShelfWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        manager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (id in appWidgetIds) manager.updateAppWidget(id, views(context))
    }

    companion object {
        private const val PREFS = "shelf_widget"

        /** Stores the snapshot sent by the app and redraws every widget. */
        fun save(context: Context, data: Map<String, Any?>) {
            val editor = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            editor.clear()
            for ((key, value) in data) {
                when (value) {
                    is String -> editor.putString(key, value)
                    is Int -> editor.putInt(key, value)
                    is Long -> editor.putInt(key, value.toInt())
                    is Boolean -> editor.putBoolean(key, value)
                }
            }
            editor.apply()
            refresh(context)
            QuoteWidgetProvider.refresh(context)
        }

        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, ShelfWidgetProvider::class.java)
            )
            for (id in ids) manager.updateAppWidget(id, views(context))
        }

        private fun views(context: Context): RemoteViews {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val views = RemoteViews(context.packageName, R.layout.shelf_widget)

            val title = prefs.getString("title", null)
            if (title.isNullOrBlank()) {
                views.setTextViewText(R.id.widget_title, "Nothing on the go")
                views.setTextViewText(R.id.widget_author, "Open Shelf to start a book")
                views.setViewVisibility(R.id.widget_progress, View.GONE)
                views.setViewVisibility(R.id.widget_page, View.GONE)
            } else {
                views.setTextViewText(R.id.widget_title, title)
                views.setTextViewText(R.id.widget_author, prefs.getString("author", ""))
                val percent = prefs.getInt("percent", -1)
                if (percent >= 0) {
                    views.setViewVisibility(R.id.widget_progress, View.VISIBLE)
                    views.setProgressBar(R.id.widget_progress, 100, percent, false)
                } else {
                    views.setViewVisibility(R.id.widget_progress, View.GONE)
                }
                views.setViewVisibility(R.id.widget_page, View.VISIBLE)
                views.setTextViewText(R.id.widget_page, prefs.getString("page", ""))
            }

            val minutes = prefs.getInt("minutesToday", 0)
            val goal = prefs.getInt("goal", 20)
            views.setTextViewText(R.id.widget_minutes, "$minutes")
            views.setTextViewText(
                R.id.widget_goal,
                if (minutes >= goal) "min today" else "of $goal min today",
            )
            views.setProgressBar(
                R.id.widget_goal_progress,
                goal.coerceAtLeast(1),
                minutes.coerceAtMost(goal.coerceAtLeast(1)),
                false
            )
            val streak = prefs.getInt("streak", 0)
            views.setTextViewText(
                R.id.widget_streak,
                if (streak > 0) "🔥 $streak-day streak" else "Read today to start a streak"
            )

            val open = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val pending = PendingIntent.getActivity(
                context,
                0,
                open,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_root, pending)
            return views
        }
    }
}
