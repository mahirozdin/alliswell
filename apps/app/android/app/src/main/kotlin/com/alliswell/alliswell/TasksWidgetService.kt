package com.alliswell.alliswell

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Color
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import es.antonborri.home_widget.HomeWidgetPlugin
import org.json.JSONObject

/** Backs the widget's scrollable bucketed task list (OPH-133). */
/// Extras the row's fill-in intent carries to the provider (OPH-188).
const val EXTRA_ACTION = "aw_action"
const val EXTRA_TASK_ID = "aw_task_id"
/// v5: an event row's day (`yyyy-MM-dd`), opened as `alliswell://day/<day>`.
const val EXTRA_DAY = "aw_day"

/// v5: the `kind` of a calendar-event row — `kWidgetKindEvent` in Dart.
const val WIDGET_KIND_EVENT = "event"

class TasksWidgetService : RemoteViewsService() {
  // OPH-336: the factory is per widget (the provider makes each widget's
  // intent unique), and it needs the id to know which list that widget shows.
  override fun onGetViewFactory(intent: Intent): RemoteViewsFactory =
    TasksRemoteViewsFactory(
      applicationContext,
      intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID),
    )
}

private data class Row(
  val section: String?, // bucket label, only on the first row of a bucket
  // OPH-188: the id was DROPPED here, which made per-row completion and
  // per-row deep links impossible even though the snapshot always carried it.
  val id: String,
  val title: String,
  val time: String?,
  val done: Boolean,
  val color: String?,
  // v5: "event" for a calendar event (no circle, opens its day), else a task.
  val kind: String? = null,
  val day: String? = null,
) {
  val isEvent: Boolean get() = kind == WIDGET_KIND_EVENT
}

class TasksRemoteViewsFactory(
  private val context: Context,
  private val widgetId: Int,
) : RemoteViewsService.RemoteViewsFactory {

  private var rows: List<Row> = emptyList()

  /// OPH-337: the snapshot's density, read together with the rows.
  private var compact = false

  /// The app's spoken "complete {title}" phrase (`strings.completeTask`).
  private var completePattern: String? = null

  /// The widget background in the light and the dark theme, read once.
  private var backgrounds: Pair<Int, Int>? = null

  private fun themeBackgrounds(): Pair<Int, Int> = backgrounds ?: run {
    fun bg(night: Int): Int {
      val config = Configuration(context.resources.configuration)
      config.uiMode = (config.uiMode and Configuration.UI_MODE_NIGHT_MASK.inv()) or night
      return context.createConfigurationContext(config).getColor(R.color.aw_widget_bg)
    }
    Pair(bg(Configuration.UI_MODE_NIGHT_NO), bg(Configuration.UI_MODE_NIGHT_YES)).also {
      backgrounds = it
    }
  }

  override fun onCreate() {}
  override fun onDataSetChanged() { rows = load() }
  override fun onDestroy() { rows = emptyList() }
  override fun getCount(): Int = rows.size
  override fun getViewTypeCount(): Int = 1
  override fun getItemId(position: Int): Long = position.toLong()
  override fun hasStableIds(): Boolean = false
  override fun getLoadingView(): RemoteViews? = null

  override fun getViewAt(position: Int): RemoteViews {
    val row = rows[position]
    val views = RemoteViews(context.packageName, R.layout.tasks_widget_row)

    if (row.section != null) {
      views.setTextViewText(R.id.aw_section, row.section)
      views.setViewVisibility(R.id.aw_section, View.VISIBLE)
    } else {
      views.setViewVisibility(R.id.aw_section, View.GONE)
    }

    // OPH-337: density, set in BOTH directions — the launcher recycles row
    // views, and a row last drawn compact keeps its padding unless told
    // otherwise. The circle keeps its size: density never shrinks what you tap.
    val pad = dp(if (compact) 0 else 2)
    views.setViewPadding(R.id.aw_row, 0, pad, 0, pad)
    views.setTextViewTextSize(R.id.aw_title, TypedValue.COMPLEX_UNIT_SP, if (compact) 14f else 16f)
    views.setTextViewTextSize(R.id.aw_time, TypedValue.COMPLEX_UNIT_SP, if (compact) 12f else 13f)

    // v5: an event is not something to tick off — a calendar glyph stands
    // where the circle would, and the circle is GONE (so nothing on the row
    // can complete it). Set in both directions: rows are recycled.
    if (row.isEvent) {
      views.setViewVisibility(R.id.aw_check, View.GONE)
      views.setViewVisibility(R.id.aw_event_icon, View.VISIBLE)
    } else {
      views.setViewVisibility(R.id.aw_event_icon, View.GONE)
      views.setViewVisibility(R.id.aw_check, View.VISIBLE)
      // OPH-497: the ring carries the project's color (the trailing dot is
      // gone); without one it is the secondary ink, or green once done. A done
      // task keeps its ring and fills green inside. All three layers are set
      // in both directions: rows are recycled. setColorFilter is remotable on
      // ImageView since API 1 — the tint-list setters are API 31+.
      val color = parseWidgetColor(row.color)
      if (color != null) {
        views.setImageViewResource(R.id.aw_check_ring, R.drawable.widget_check_ring)
        views.setInt(R.id.aw_check_ring, "setColorFilter", color)
      } else {
        // Review fix: no project color → a drawable whose stroke is an
        // @color resource, so the LAUNCHER resolves it for its current night
        // mode. A tint int resolved here went stale after a light/dark switch
        // (light secondary on the dark background is 2.1:1, under W2's 3:1).
        // A transparent SRC_ATOP filter is the identity: it clears the tint a
        // recycled row may still carry.
        views.setImageViewResource(
          R.id.aw_check_ring,
          if (row.done) R.drawable.widget_check_ring_success else R.drawable.widget_check_ring_secondary,
        )
        views.setInt(R.id.aw_check_ring, "setColorFilter", Color.TRANSPARENT)
      }
      views.setViewVisibility(R.id.aw_check_fill, if (row.done) View.VISIBLE else View.GONE)
      // W2: a project color under 3:1 against the background gets a neutral
      // inner ring, so the circle still reads as a boundary. The user's color
      // is a fixed int while the launcher may switch themes without asking
      // this factory to rebind, so it is checked against BOTH themes'
      // backgrounds: failing either shows the inner ring.
      val needsInner = color != null &&
        widgetRingNeedsInnerInEitherTheme(color, themeBackgrounds())
      views.setViewVisibility(R.id.aw_check_inner, if (needsInner) View.VISIBLE else View.GONE)
    }
    views.setTextViewText(R.id.aw_title, row.title)
    // Review fix: the complete target is a frame of decorative images, so it
    // names itself — the app's "complete <title>" phrase iOS speaks too
    // (awCompleteLabel, OPH-451). Event and "+N" rows draw no circle; cleared.
    views.setContentDescription(
      R.id.aw_check,
      if (row.isEvent || row.id.isEmpty()) null else widgetCompleteLabel(row.title, completePattern),
    )

    if (!row.time.isNullOrEmpty()) {
      views.setTextViewText(R.id.aw_time, row.time)
      views.setViewVisibility(R.id.aw_time, View.VISIBLE)
    } else {
      views.setViewVisibility(R.id.aw_time, View.GONE)
    }

    // OPH-188/189: two DIFFERENT fill-in intents on one row. The row opens its
    // own task; the circle completes it in the background. Both flow through
    // the provider's PendingIntent template, which is why the data has to be
    // an intent-extra rather than a second PendingIntent (RemoteViews can hold
    // only one template per collection).
    if (row.isEvent) {
      // v5: an event row opens Home on its day. No completion fill-in exists
      // for it at all — the circle above is GONE and is never wired.
      views.setOnClickFillInIntent(
        R.id.aw_row,
        Intent().putExtra(EXTRA_ACTION, "openDay").putExtra(EXTRA_DAY, row.day.orEmpty()),
      )
      return views
    }
    // OPH-497: the "+N" row (no id) is a count, not a task: no circle — before
    // this it drew one that completed nothing. Its row tap stays the old
    // no-op (an empty id), which also resets a recycled row's fill-in.
    if (row.id.isEmpty()) {
      views.setViewVisibility(R.id.aw_check, View.GONE)
      views.setOnClickFillInIntent(R.id.aw_row, Intent().putExtra(EXTRA_ACTION, "open").putExtra(EXTRA_TASK_ID, ""))
      return views
    }
    views.setOnClickFillInIntent(
      R.id.aw_row,
      Intent().putExtra(EXTRA_ACTION, "open").putExtra(EXTRA_TASK_ID, row.id),
    )
    if (!row.done) {
      views.setOnClickFillInIntent(
        R.id.aw_check,
        Intent().putExtra(EXTRA_ACTION, "complete").putExtra(EXTRA_TASK_ID, row.id),
      )
    }
    return views
  }

  private fun load(): List<Row> {
    val raw = HomeWidgetPlugin.getData(context)
      .getString(KEY_SNAPSHOT, null) ?: return emptyList()
    return try {
      val snapshot = JSONObject(raw)
      compact = snapshot.optString("density") == "compact"
      completePattern = snapshot.optJSONObject("strings")?.optString("completeTask")
      // OPH-336: this widget's list — the whole one, or its project's view.
      val shown = selectWidgetView(snapshot, TasksWidgetConfig.listFor(context, widgetId))
      val buckets = shown.getJSONArray("buckets")
      val out = mutableListOf<Row>()
      for (b in 0 until buckets.length()) {
        val bucket = buckets.getJSONObject(b)
        val label = bucket.optString("label")
        val items = bucket.getJSONArray("items")
        for (i in 0 until items.length()) {
          val task = items.getJSONObject(i)
          out.add(
            Row(
              section = if (i == 0) label else null,
              id = task.optString("id"),
              title = task.optString("title"),
              time = task.optString("time"),
              done = task.optBoolean("done", false),
              color = task.optString("projectColor"),
              kind = task.optString("kind"),
              day = task.optString("day"),
            ),
          )
        }
        val more = bucket.optInt("more", 0)
        if (more > 0) out.add(Row(null, "", "+$more", null, false, null))
      }
      out
    } catch (_: Exception) {
      emptyList()
    }
  }

  private fun dp(value: Int): Int =
    Math.round(value * context.resources.displayMetrics.density)
}
