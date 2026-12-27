package com.pratyush.embelia

import android.app.Activity
import android.os.Bundle
import android.widget.TextView
import androidx.activity.ComponentActivity
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.PermissionController
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.ExerciseSessionRecord
import androidx.health.connect.client.records.Record
import androidx.health.connect.client.records.SleepSessionRecord
import androidx.health.connect.client.records.StepsRecord
import androidx.health.connect.client.request.ReadRecordsRequest
import androidx.health.connect.client.time.TimeRangeFilter
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.time.Instant
import java.time.temporal.ChronoUnit
import kotlin.math.max
import kotlin.math.min
import kotlin.reflect.KClass
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.launch

/**
 * Reads sleep and activity from Health Connect. It never writes to it. It gives
 * the same answers as HealthReader in ios/Runner/AppDelegate.swift.
 */
class HealthReader(private val activity: ComponentActivity) : MethodChannel.MethodCallHandler {
    private val permissions = setOf(
        HealthPermission.getReadPermission(SleepSessionRecord::class),
        HealthPermission.getReadPermission(StepsRecord::class),
        HealthPermission.getReadPermission(ExerciseSessionRecord::class),
    )
    private val notAsleep = setOf(
        SleepSessionRecord.STAGE_TYPE_AWAKE,
        SleepSessionRecord.STAGE_TYPE_AWAKE_IN_BED,
        SleepSessionRecord.STAGE_TYPE_OUT_OF_BED,
    )

    /** The 'connect' call waiting for the user's answer. */
    private var asking: MethodChannel.Result? = null
    private val ask = activity.registerForActivityResult(
        PermissionController.createRequestPermissionResultContract()
    ) { granted ->
        asking?.success(granted.any { it in permissions })
        asking = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "connect" && call.method != "day") return result.notImplemented()
        MainScope().launch {
            try {
                // Null when Health Connect is missing or out of date.
                val client =
                    if (HealthConnectClient.getSdkStatus(activity) == HealthConnectClient.SDK_AVAILABLE) {
                        HealthConnectClient.getOrCreate(activity)
                    } else {
                        null
                    }
                if (call.method == "connect") {
                    connect(client, result)
                } else {
                    val times = (call.arguments as? List<*>)?.filterIsInstance<Double>()
                    result.success(
                        if (client == null || times?.size != 4) null
                        else day(client, times.map { it.toLong() })
                    )
                }
            } catch (e: Exception) {
                result.error("health", e.message, null)
            }
        }
    }

    private suspend fun connect(client: HealthConnectClient?, result: MethodChannel.Result) {
        if (client == null) return result.success(false)
        if (client.permissionController.getGrantedPermissions().containsAll(permissions)) {
            return result.success(true)
        }
        asking?.success(false)
        asking = result
        ask.launch(permissions)
    }

    /** [times] are the start and end of the night, then of the active day. */
    private suspend fun day(client: HealthConnectClient, times: List<Long>): Map<String, Double> {
        val (nightStart, nightEnd, dayStart, dayEnd) = times
        val granted = client.permissionController.getGrantedPermissions()
        val answer = mutableMapOf<String, Double>()

        val asleep = read(client, granted, SleepSessionRecord::class, nightStart, nightEnd)
            .flatMap { session ->
                // Many apps record a night without its stages.
                if (session.stages.isEmpty()) {
                    listOf(span(session.startTime, session.endTime))
                } else {
                    session.stages.filter { it.stage !in notAsleep }
                        .map { span(it.startTime, it.endTime) }
                }
            }
        val slept = covered(asleep, nightStart, nightEnd)
        if (slept > 0) answer["sleep"] = slept / 3_600_000.0

        val activeMinutes = mutableListOf<Double>()
        val exercise = read(client, granted, ExerciseSessionRecord::class, dayStart, dayEnd)
        val exercised = covered(exercise.map { span(it.startTime, it.endTime) }, dayStart, dayEnd)
        if (exercised > 0) activeMinutes += exercised / 60_000.0

        // A phone alone only counts steps. 100 a minute is a brisk walk.
        val steps = read(client, granted, StepsRecord::class, dayStart, dayEnd)
            .map { span(it.startTime, it.endTime) to it.count }
            .filter { (time, _) -> time.last > dayStart && time.first < dayEnd }
        if (steps.isNotEmpty()) {
            val brisk = steps.filter { (time, count) ->
                time.last > time.first && count * 60_000.0 / (time.last - time.first) >= 100
            }
            activeMinutes += covered(brisk.map { it.first }, dayStart, dayEnd) / 60_000.0
        }
        activeMinutes.maxOrNull()?.let { answer["minutes"] = it }
        return answer
    }

    private suspend fun <T : Record> read(
        client: HealthConnectClient,
        granted: Set<String>,
        type: KClass<T>,
        from: Long,
        to: Long,
    ): List<T> {
        if (HealthPermission.getReadPermission(type) !in granted) return emptyList()
        // A record that began before the window can still reach into it.
        val range = TimeRangeFilter.between(
            Instant.ofEpochMilli(from).minus(1, ChronoUnit.DAYS),
            Instant.ofEpochMilli(to),
        )
        val found = mutableListOf<T>()
        var page: String? = null
        do {
            val response = client.readRecords(ReadRecordsRequest(type, range, pageToken = page))
            found += response.records
            page = response.pageToken
        } while (!page.isNullOrEmpty())
        return found
    }

    private fun span(start: Instant, end: Instant) = start.toEpochMilli()..end.toEpochMilli()
}

/**
 * Milliseconds of [from] to [to] covered by [spans]. A phone and a watch often
 * record the same minutes, so overlaps count once.
 */
internal fun covered(spans: List<LongRange>, from: Long, to: Long): Long {
    var total = 0L
    var reached = from
    for (span in spans.sortedBy { it.first }) {
        val start = max(span.first, reached)
        val end = min(span.last, to)
        if (end > start) {
            total += end - start
            reached = end
        }
    }
    return total
}

/** Health Connect opens this to show why the app wants to read health data. */
class HealthRationaleActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val padding = (24 * resources.displayMetrics.density).toInt()
        setContentView(TextView(this).apply {
            text = "Embelia reads your sleep and activity to fill in your daily check-in and " +
                "health score. They are saved to your account and never sent to the AI assistant."
            textSize = 16f
            setPadding(padding, padding, padding, padding)
        })
    }
}
