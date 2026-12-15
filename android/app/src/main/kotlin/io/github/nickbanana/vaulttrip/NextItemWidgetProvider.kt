package io.github.nickbanana.vaulttrip

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.graphics.BitmapFactory
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONArray

/**
 * 「下一個行程」桌面小工具。畫面都由 Dart 畫成圖片（見 lib/services/widget/），
 * 這裡只依現在的時間，從 Dart 存的畫面表挑出該貼哪一張、點了開哪裡。
 * 到切換時間時，home_widget 的排程會叫這個 provider 重畫。
 */
class NextItemWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val frame = currentFrame(widgetData)
        val bitmap = frame?.first?.let { BitmapFactory.decodeFile(it) }
        val uri = frame?.second?.let { Uri.parse(it) }
        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.next_item_widget)
            if (bitmap != null) {
                views.setImageViewBitmap(R.id.next_item_image, bitmap)
                views.setViewVisibility(R.id.next_item_image, View.VISIBLE)
                views.setViewVisibility(R.id.next_item_hint, View.GONE)
            } else {
                views.setViewVisibility(R.id.next_item_image, View.GONE)
                views.setViewVisibility(R.id.next_item_hint, View.VISIBLE)
            }
            views.setOnClickPendingIntent(
                R.id.next_item_root,
                HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, uri),
            )
            appWidgetManager.updateAppWidget(id, views)
        }
    }

    /** 畫面表裡 from 不晚於現在的最後一筆：圖片路徑與點擊網址。沒有畫面表時為 null */
    private fun currentFrame(data: SharedPreferences): Pair<String, String>? {
        val raw = data.getString("next_item_frames", null) ?: return null
        return try {
            val frames = JSONArray(raw)
            val now = System.currentTimeMillis()
            var pick = 0
            for (i in 0 until frames.length()) {
                if (frames.getJSONObject(i).getLong("from") <= now) pick = i
            }
            if (frames.length() == 0) return null
            val frame = frames.getJSONObject(pick)
            Pair(frame.getString("image"), frame.getString("uri"))
        } catch (e: Exception) {
            null
        }
    }
}
