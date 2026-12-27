/// Lifecycle state of a task. Persisted as its lowercase name
/// (`'active'`/`'completed'`/`'missed'`); an unknown or missing value reads
/// back as [active] so legacy task docs (which had no status field) migrate
/// non-destructively.
enum TaskStatus {
  active,
  completed,
  missed;

  String get value => name;

  static TaskStatus fromValue(String? value) {
    switch (value) {
      case 'completed':
        return TaskStatus.completed;
      case 'missed':
        return TaskStatus.missed;
      default:
        return TaskStatus.active;
    }
  }
}

/// A single task and its completion outcome. Timestamps are epoch milliseconds.
///
/// Pure (no Flutter/Firebase) so [ScoreEngine] stays unit testable and the
/// model can be reused for reads, writes, and the scoring engine alike.
/// Firestore docs live at `users/{email}/totalTask/{autoId}`; [id] is that auto
/// id. `fromMap` is migration-friendly: it derives the new fields from a legacy
/// doc that only had `taskStartTime`/`taskTotalTime`.
class TaskRecord {
  /// Firestore document id (an auto id). Null for a not-yet-persisted record.
  final String? id;
  final String taskName;
  final double taskTotalTime;

  /// When the task was created (epoch ms).
  final int createdAt;

  /// Explicit due date (epoch ms). On-time is judged against this.
  final int dueAt;
  final TaskStatus status;

  /// When the task was completed (epoch ms); null until completed.
  final int? completedAt;

  /// Whether the completion beat [dueAt]; null until completed.
  final bool? onTime;

  const TaskRecord({
    this.id,
    required this.taskName,
    required this.taskTotalTime,
    required this.createdAt,
    required this.dueAt,
    this.status = TaskStatus.active,
    this.completedAt,
    this.onTime,
  });

  static const int _hourMs = 3600000;

  /// A fresh active task. [dueAt] defaults to [now] + [taskTotalTime] hours,
  /// preserving the old "complete within taskTotalTime hours" semantics.
  factory TaskRecord.create({
    required String taskName,
    required double taskTotalTime,
    required int now,
    int? dueAt,
  }) {
    return TaskRecord(
      taskName: taskName,
      taskTotalTime: taskTotalTime,
      createdAt: now,
      dueAt: dueAt ?? now + (taskTotalTime * _hourMs).round(),
      status: TaskStatus.active,
    );
  }

  factory TaskRecord.fromMap(Map<String, dynamic> map, {String? id}) {
    int? asMs(dynamic v) => (v as num?)?.toInt();

    final totalTime = (map['taskTotalTime'] as num?)?.toDouble() ?? 0.0;
    // createdAt is the new name; fall back to legacy taskStartTime, then 0.
    final createdAt = asMs(map['createdAt']) ?? asMs(map['taskStartTime']) ?? 0;
    // Derive dueAt for legacy docs from the old elapsed-time semantics.
    final dueAt =
        asMs(map['dueAt']) ?? createdAt + (totalTime * _hourMs).round();

    return TaskRecord(
      id: id,
      taskName: (map['taskName'] as String?) ?? '',
      taskTotalTime: totalTime,
      createdAt: createdAt,
      dueAt: dueAt,
      status: TaskStatus.fromValue(map['status'] as String?),
      completedAt: asMs(map['completedAt']),
      onTime: map['onTime'] as bool?,
    );
  }

  /// Firestore representation. Also writes legacy `taskStartTime` so the current
  /// home list (which still reads it) renders unchanged during the migration
  /// window. `completedAt`/`onTime` are omitted while null.
  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'taskName': taskName,
      'taskTotalTime': taskTotalTime,
      'createdAt': createdAt,
      'dueAt': dueAt,
      'status': status.value,
      'taskStartTime': createdAt, // legacy, for the current UI
      if (completedAt != null) 'completedAt': completedAt,
      if (onTime != null) 'onTime': onTime,
    };
  }
}
