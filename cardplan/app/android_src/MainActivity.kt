package com.kepler.card_planner

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject

/** Bill reminders: Flutter sends the list; Android alarms fire even when the app is closed. */
object Reminders {
    private const val PREFS = "card_reminders"
    const val CHANNEL = "bills"

    fun store(ctx: Context, items: JSONArray) =
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString("items", items.toString()).apply()

    fun load(ctx: Context): JSONArray =
        try { JSONArray(ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString("items", "[]")) } catch (e: Throwable) { JSONArray() }

    private fun pending(ctx: Context, o: JSONObject): PendingIntent {
        val i = Intent(ctx, ReminderReceiver::class.java)
            .putExtra("id", o.getInt("id")).putExtra("title", o.getString("title")).putExtra("body", o.getString("body"))
        return PendingIntent.getBroadcast(ctx, o.getInt("id"), i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    fun schedule(ctx: Context, items: JSONArray) {
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val old = load(ctx)
        for (k in 0 until old.length()) am.cancel(pending(ctx, old.getJSONObject(k)))
        val now = System.currentTimeMillis()
        for (k in 0 until items.length()) {
            val o = items.getJSONObject(k)
            val at = o.getLong("at")
            if (at > now) am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending(ctx, o))
        }
        store(ctx, items)
    }

    fun channel(ctx: Context) {
        if (Build.VERSION.SDK_INT >= 26) {
            val nm = ctx.getSystemService(NotificationManager::class.java)
            nm.createNotificationChannel(NotificationChannel(CHANNEL, "Bill reminders", NotificationManager.IMPORTANCE_HIGH))
        }
    }
}

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        Reminders.channel(ctx)
        val open = PendingIntent.getActivity(ctx, 0, Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val n = NotificationCompat.Builder(ctx, Reminders.CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_card)
            .setContentTitle(intent.getStringExtra("title"))
            .setContentText(intent.getStringExtra("body"))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setContentIntent(open)
            .build()
        try {
            (ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).notify(intent.getIntExtra("id", 1), n)
        } catch (e: SecurityException) {}
    }
}

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        Reminders.schedule(ctx, Reminders.load(ctx))
    }
}

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        Reminders.channel(this)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cardplan/reminders").setMethodCallHandler { call, result ->
            if (call.method == "schedule") {
                try {
                    val list = call.argument<List<Map<String, Any>>>("items") ?: emptyList()
                    val arr = JSONArray()
                    for (m in list) arr.put(JSONObject(m))
                    Reminders.schedule(this, arr)
                    result.success(true)
                } catch (e: Throwable) {
                    result.error("SCHEDULE", e.message, null)
                }
            } else result.notImplemented()
        }
    }
}
