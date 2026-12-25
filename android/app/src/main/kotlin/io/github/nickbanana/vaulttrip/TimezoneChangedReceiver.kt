package io.github.nickbanana.vaulttrip

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log
import com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver
import java.util.TimeZone
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

/**
 * 手機換時區時（例如飛機落地），不用打開 app 就把待辦提醒改成當地時間。
 *
 * 提醒由 flutter_local_notifications 排成固定的時間點，連同牆上時間與時區存在
 * SharedPreferences。這裡把沒標時區的提醒改成新時區，再請套件用開機時的流程重排。
 * 依賴套件（22.x）的儲存格式：格式變了就什麼都不做，打開 app 時 Dart 端仍會重排
 * （`reminder_provider.dart` 的 `_clearIfOutdated`）。升級套件時要重新確認。
 */
class TimezoneChangedReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_TIMEZONE_CHANGED) return
        val prefs = context.getSharedPreferences(STORE, Context.MODE_PRIVATE)
        val json = prefs.getString(STORE, null) ?: return
        val updated = try {
            withLocalZone(json, TimeZone.getDefault().id)
        } catch (e: JSONException) {
            Log.w(TAG, "看不懂已排的提醒，等打開 app 再重排", e)
            return
        } ?: return
        // 套件接著會讀同一份設定，apply 會先更新記憶體裡的內容
        prefs.edit().putString(STORE, updated).apply()
        ScheduledNotificationBootReceiver()
            .onReceive(context, Intent(Intent.ACTION_MY_PACKAGE_REPLACED))
    }

    companion object {
        private const val TAG = "TimezoneChanged"

        /** 套件存已排通知的檔名，也是裡面的 key */
        private const val STORE = "scheduled_notifications"

        /** 把沒標時區的提醒改成 [zone]；沒有任何一則要改時回傳 null */
        fun withLocalZone(json: String, zone: String): String? {
            val items = JSONArray(json)
            var changed = false
            for (i in 0 until items.length()) {
                val item = items.getJSONObject(i)
                if (!item.has("timeZoneName") || item.getString("timeZoneName") == zone) continue
                // payload 由 Dart 端的 reminder_payload.dart 寫入；有 z 就是標了時區（JST）
                val payload = JSONObject(item.optString("payload"))
                if (payload.has("z")) continue
                item.put("timeZoneName", zone)
                changed = true
            }
            return if (changed) items.toString() else null
        }
    }
}
