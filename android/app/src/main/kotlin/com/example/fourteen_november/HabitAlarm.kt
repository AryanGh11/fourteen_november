package com.aryan_dev.fourteen_november

import android.os.Build
import org.json.JSONArray
import android.content.Intent
import android.content.Context
import android.app.AlarmManager
import android.app.Notification
import android.app.PendingIntent
import java.util.GregorianCalendar
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.pm.PackageManager

class HabitAlarm : BroadcastReceiver() {
    companion object {
        private const val CHANNEL = "habit_reminders"
        private const val ACTION = "com.aryan_dev.fourteen_november.HABIT"

        fun replace(context: Context, plan: JSONArray) {
            val prefs = context.getSharedPreferences(CHANNEL, Context.MODE_PRIVATE)
            val alarms = context.getSystemService(AlarmManager::class.java)
            val previous = prefs.getInt("count", 0)
            for (index in 0 until maxOf(previous, plan.length())) {
                val intent = Intent(context, HabitAlarm::class.java).setAction(ACTION)
                val entry = plan.optJSONObject(index)
                val pending = PendingIntent.getBroadcast(
                    context, index, intent.putExtra("index", index)
                        .putExtra("title", entry?.getString("title")),
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
                )
                alarms.cancel(pending)
                if (entry == null) continue
                val date = GregorianCalendar().apply {
                    clear()
                    set(entry.getInt("year"), entry.getInt("month") - 1, entry.getInt("day"),
                        entry.getInt("hour"), entry.getInt("minute"))
                }
                if (date.timeInMillis > System.currentTimeMillis()) {
                    alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, date.timeInMillis, pending)
                }
            }
            prefs.edit().putString("plan", plan.toString()).putInt("count", plan.length()).apply()
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ACTION) {
            val prefs = context.getSharedPreferences(CHANNEL, Context.MODE_PRIVATE)
            val plan = prefs.getString("plan", null) ?: return
            replace(context, JSONArray(plan))
            return
        }
        if (Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission("android.permission.POST_NOTIFICATIONS") !=
                PackageManager.PERMISSION_GRANTED
        ) return
        val manager = context.getSystemService(NotificationManager::class.java)
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(NotificationChannel(
                CHANNEL, "Habit reminders", NotificationManager.IMPORTANCE_DEFAULT
            ))
            Notification.Builder(context, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        val open = PendingIntent.getActivity(
            context, 0, Intent(context, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE
        )
        val notification = builder.setSmallIcon(R.drawable.ic_habit)
            .setContentTitle("14 November 💕").setContentText(intent.getStringExtra("title"))
            .setContentIntent(open).setAutoCancel(true).build()
        manager.notify(CHANNEL, intent.getIntExtra("index", 0), notification)
    }
}
