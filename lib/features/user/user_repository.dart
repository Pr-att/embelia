import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:embelia/features/tasks/task_record.dart';

typedef Recommendation = ({String name, double hours});

/// The day-based streak, as stored in the user's record.
typedef Streak = ({int current, int longest, String? lastActive});

/// All Firestore access of the app. Records are at `users/{email}`, their tasks
/// in `users/{email}/totalTask`.
class UserRepository {
  UserRepository({FirebaseFirestore? firestore}) : _given = firestore;

  final FirebaseFirestore? _given;
  FirebaseFirestore get _db => _given ?? FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> _user(String email) =>
      _db.collection('users').doc(email);

  CollectionReference<Map<String, dynamic>> _tasks(String email) =>
      _user(email).collection('totalTask');

  // --- The user's record ----------------------------------------------------

  /// Null if there is no record.
  Future<Map<String, dynamic>?> load(String email) async =>
      (await _user(email).get()).data();

  /// The copy saved on this phone, or null.
  Future<Map<String, dynamic>?> cached(String email) async {
    try {
      return (await _user(email).get(const GetOptions(source: Source.cache)))
          .data();
    } on FirebaseException {
      return null; // Nothing saved on this phone yet.
    }
  }

  Future<void> create(String email, Map<String, dynamic> record) =>
      _user(email).set(record);

  Future<void> merge(String email, Map<String, dynamic> fields) =>
      _user(email).set(fields, SetOptions(merge: true));

  /// Replaces each of the [fields] as a whole.
  Future<void> update(String email, Map<String, dynamic> fields) =>
      _user(email).update(fields);

  /// Writes one entry of the map stored in [field].
  Future<void> updateEntry(
          String email, String field, String key, Object? value) =>
      _user(email).update({
        FieldPath([field, key]): value,
      });

  /// [cost] is what the user paid in coins to get the streak back.
  Future<void> saveStreak(String email, Streak streak, {int? cost}) =>
      _user(email).update({
        if (cost != null) 'prizeMoney': FieldValue.increment(-cost),
        ..._streakFields(streak),
      });

  Map<String, dynamic> _streakFields(Streak streak) => {
        'currentStreak': streak.current,
        'longestStreak': streak.longest,
        'lastActiveDate': streak.lastActive,
      };

  // --- Tasks ----------------------------------------------------------------

  Stream<List<TaskRecord>> tasks(String email) =>
      _tasks(email).snapshots().map(_records);

  Stream<List<Recommendation>> recommendedTasks() =>
      _db.collection('recommendedTasks').snapshots().map((s) => [
            for (final d in s.docs)
              (
                name: '${d.data()['taskName']}',
                // Stored as text in some documents.
                hours: double.tryParse('${d.data()['taskTotalTime']}') ?? 1
              )
          ]);

  List<TaskRecord> _records(QuerySnapshot<Map<String, dynamic>> snapshot) =>
      [for (final d in snapshot.docs) TaskRecord.fromMap(d.data(), id: d.id)];

  /// All tasks, or null if only this phone's list could be read.
  Future<List<TaskRecord>?> serverTasks(String email) async {
    final snapshot = await _tasks(email).get();
    return snapshot.metadata.isFromCache ? null : _records(snapshot);
  }

  Future<TaskRecord?> task(String email, String id) async {
    final snapshot = await _tasks(email).doc(id).get();
    final data = snapshot.data();
    return data == null ? null : TaskRecord.fromMap(data, id: id);
  }

  /// Creates the task (auto id) and counts it, in one atomic batch.
  Future<void> addTask(String email, Map<String, dynamic> task) {
    // FieldValue.increment avoids a read-modify-write race on totalTask.
    final batch = _db.batch()
      ..set(_tasks(email).doc(), task)
      ..update(_user(email), {'totalTask': FieldValue.increment(1)});
    return batch.commit();
  }

  Future<void> markMissed(String email, List<String> ids) {
    // ponytail: one batch holds 500 writes; split it if anyone gets there.
    final batch = _db.batch();
    for (final id in ids) {
      batch.update(_tasks(email).doc(id), {'status': TaskStatus.missed.value});
    }
    return batch.commit();
  }

  /// Marks the task done and awards it in one atomic batch, so a partial
  /// failure can never leave a task completed but not awarded (which the status
  /// guard would then block from a retry).
  Future<void> completeTask(
    String email,
    String id, {
    required int completedAt,
    required bool onTime,
    required int dueAt,
    required int xpAward,
    required int coinsAward,
    required Streak streak,
  }) {
    final batch = _db.batch()
      ..update(_tasks(email).doc(id), {
        'status': TaskStatus.completed.value,
        'completedAt': completedAt,
        'onTime': onTime,
        // So a legacy doc that never stored one is right in the history.
        'dueAt': dueAt,
      })
      // xp and coins use increment to avoid a counter race; streak values are
      // computed, so written directly.
      ..update(_user(email), {
        'xp': FieldValue.increment(xpAward),
        'prizeMoney': FieldValue.increment(coinsAward),
        ..._streakFields(streak),
      });
    return batch.commit();
  }

  /// Takes back [completeTask]: the task is active again, the awards are
  /// subtracted and [streak] is restored.
  Future<void> undoCompletion(
    String email,
    String id, {
    required int xpAward,
    required int coinsAward,
    required Streak streak,
  }) {
    final batch = _db.batch()
      ..update(_tasks(email).doc(id), {
        'status': TaskStatus.active.value,
        'completedAt': FieldValue.delete(),
        'onTime': FieldValue.delete(),
      })
      ..update(_user(email), {
        'xp': FieldValue.increment(-xpAward),
        'prizeMoney': FieldValue.increment(-coinsAward),
        ..._streakFields(streak),
      });
    return batch.commit();
  }

  // --- Account deletion -----------------------------------------------------

  /// Deletes the record and every task of it.
  Future<void> deleteAll(String email) async {
    while (true) {
      final tasks = await _tasks(email)
          .limit(500)
          .get(const GetOptions(source: Source.server));
      if (tasks.docs.isEmpty) break;
      final batch = _db.batch();
      for (final task in tasks.docs) {
        batch.delete(task.reference);
      }
      await batch.commit();
    }
    await _user(email).delete();
  }
}
