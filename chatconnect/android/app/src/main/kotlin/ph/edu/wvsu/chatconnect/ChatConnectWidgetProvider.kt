package ph.edu.wvsu.chatconnect

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

/**
 * Renders the ChatConnect home screen widget: a time-of-day greeting and
 * check-in streak, the quote of the day, a one-tap mood check-in, and
 * shortcuts to Kai, the breathing exercise and SOS.
 *
 * Data comes from [widgetData], which Flutter writes via
 * `HomeWidget.saveWidgetData` in `lib/services/home_widget_service.dart` —
 * this class never talks to the Flutter engine directly. Every tap opens
 * the app with a `chatconnect://` link that `lib/router/app_router.dart`
 * routes (see `HomeWidgetService.WidgetLink`).
 */
class ChatConnectWidgetProvider : HomeWidgetProvider() {

  private data class Mood(val label: String, val viewId: Int, val background: Int)

  private val moods = listOf(
      Mood("Happy", R.id.widget_mood_happy, R.drawable.widget_background_happy),
      Mood("Okay", R.id.widget_mood_okay, R.drawable.widget_background_okay),
      Mood("Sad", R.id.widget_mood_sad, R.drawable.widget_background_sad),
      Mood("Angry", R.id.widget_mood_angry, R.drawable.widget_background_angry),
      Mood("Anxious", R.id.widget_mood_anxious, R.drawable.widget_background_anxious),
  )

  private fun greeting(firstName: String?): String {
    val hour = Calendar.getInstance().get(Calendar.HOUR_OF_DAY)
    val part = when {
      hour < 5 -> "Hi"
      hour < 12 -> "Good morning"
      hour < 18 -> "Good afternoon"
      else -> "Good evening"
    }
    return if (firstName.isNullOrBlank()) "$part!" else "$part, $firstName"
  }

  private fun today(): String =
      SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())

  override fun onUpdate(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetIds: IntArray,
      widgetData: SharedPreferences,
  ) {
    val firstName = widgetData.getString("first_name", null)
    // Stored as text so an Int/Long mismatch can never crash the widget.
    val streak = widgetData.getString("streak_days", null)?.toIntOrNull() ?: 0
    // Only treat the mood as "today's" if it was logged today, so yesterday's
    // highlight doesn't linger.
    val moodLabel = widgetData.getString("mood_label", null)
        ?.takeIf { widgetData.getString("mood_date", null) == today() }
    val todaysMood = moods.firstOrNull { it.label == moodLabel }

    fun link(path: String) = HomeWidgetLaunchIntent.getActivity(
        context,
        MainActivity::class.java,
        Uri.parse("chatconnect://$path"),
    )

    appWidgetIds.forEach { widgetId ->
      val views = RemoteViews(context.packageName, R.layout.chatconnect_widget).apply {
        setTextViewText(R.id.widget_greeting, greeting(firstName))

        if (streak > 0) {
          setTextViewText(R.id.widget_streak, "🔥 $streak-day streak")
          setViewVisibility(R.id.widget_streak, View.VISIBLE)
        } else {
          setViewVisibility(R.id.widget_streak, View.GONE)
        }

        setTextViewText(
            R.id.widget_quote_text,
            widgetData.getString("quote_text", null)
                ?: context.getString(R.string.widget_default_quote),
        )
        setTextViewText(
            R.id.widget_quote_author,
            widgetData.getString("quote_author", null)
                ?: context.getString(R.string.widget_default_author),
        )

        setInt(
            R.id.widget_container,
            "setBackgroundResource",
            todaysMood?.background ?: R.drawable.widget_background,
        )

        moods.forEach { mood ->
          setInt(
              mood.viewId,
              "setBackgroundResource",
              if (mood == todaysMood) R.drawable.widget_pill_selected
              else R.drawable.widget_pill,
          )
          setOnClickPendingIntent(mood.viewId, link("mood/${mood.label}"))
        }

        setOnClickPendingIntent(R.id.widget_btn_kai, link("kai"))
        setOnClickPendingIntent(R.id.widget_btn_breathe, link("breathe"))
        setOnClickPendingIntent(R.id.widget_btn_sos, link("sos"))
        // Anywhere else (greeting, quote) opens the home screen.
        setOnClickPendingIntent(R.id.widget_container, link("home"))
      }

      appWidgetManager.updateAppWidget(widgetId, views)
    }
  }
}
