package com.fajralarm.fajr_smart_alarm

import android.app.AlarmManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

// AlarmPlugin owns a process-wide callback. Never register a competing engine.
object Renewal {
    private const val JOB = 46291
    private const val CHANNEL = "fajr_smart_alarm/renewal"
    private var engine: FlutterEngine? = null
    private var attached = false
    private var pending: ((Boolean) -> Unit)? = null
    private var ready = false

    fun acquire(context: Context, activity: Boolean): FlutterEngine {
        if (activity) attached = true
        engine?.let { return it }
        val app = context.applicationContext
        val value = FlutterEngine(app)
        engine = value
        MethodChannel(value.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "ready" -> {
                    ready = true
                    result.success(null)
                    request()
                }
                "enabled" -> {
                    try {
                        val enabled = call.arguments == true
                        val manager = app.getSystemService(Context.ALARM_SERVICE) as AlarmManager
                        val token = token(app)
                        if (!enabled) {
                            manager.cancel(token)
                        } else if (!armed) {
                            arm(app)
                        }
                        armed = enabled
                        result.success(null)
                    } catch (error: RuntimeException) {
                        result.error("renewal", error.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }
        value.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
        return value
    }

    private var restore = false
    private var armed = false
    private fun token(context: Context) = PendingIntent.getBroadcast(
        context, JOB, Intent(context, RenewalReceiver::class.java),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )

    fun arm(context: Context) {
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val interval = AlarmManager.INTERVAL_HALF_DAY
        manager.setInexactRepeating(AlarmManager.ELAPSED_REALTIME_WAKEUP,
            SystemClock.elapsedRealtime() + interval, interval, token(context))
        armed = true
    }

    fun enqueue(context: Context, systemEvent: Boolean) {
        restore = restore || systemEvent
        val scheduler = context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler
        scheduler.schedule(JobInfo.Builder(JOB, ComponentName(context, RenewalJob::class.java))
            .setOverrideDeadline(60_000L).build())
    }

    fun run(context: Context, done: (Boolean) -> Unit) {
        pending = done
        acquire(context, false)
        if (ready) request()
    }

    private fun request() {
        val callback = pending ?: return
        val current = engine ?: return
        MethodChannel(current.dartExecutor.binaryMessenger, CHANNEL).invokeMethod(
            "refresh", restore, object : MethodChannel.Result {
                override fun success(result: Any?) {
                    if (pending !== callback) return
                    if (result == true) restore = false
                    callback(result != true)
                }
                override fun error(code: String, message: String?, details: Any?) = success(false)
                override fun notImplemented() = success(false)
            })
    }

    fun release(activity: Boolean) {
        if (activity) attached = false else pending = null
        if (attached || pending != null) return
        val old = engine
        engine = null
        ready = false
        old?.destroy()
    }
}

class RenewalReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        // System events also bootstrap upgrades from versions without renewal.
        Renewal.enqueue(context, intent.action != null)
    }
}

class RenewalJob : JobService() {
    private val handler = Handler(Looper.getMainLooper())
    private var active: JobParameters? = null
    private val timeout = Runnable { finish(true) }
    private fun finish(retry: Boolean) {
        val params = active ?: return
        active = null
        handler.removeCallbacks(timeout)
        jobFinished(params, retry)
        handler.post { if (active == null) Renewal.release(false) }
    }
    override fun onStartJob(params: JobParameters): Boolean {
        active = params
        handler.postDelayed(timeout, 90_000L)
        handler.post {
            if (active === params) {
                try { Renewal.run(this, ::finish) }
                catch (_: RuntimeException) { finish(true) }
            }
        }
        return true
    }
    override fun onStopJob(params: JobParameters): Boolean {
        active = null
        handler.removeCallbacks(timeout)
        Renewal.release(false)
        return true
    }
}
