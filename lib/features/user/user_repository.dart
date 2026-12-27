import 'package:cloud_firestore/cloud_firestore.dart';

/// The day-based streak, as stored in the user's record.
typedef Streak = ({int current, int longest, String? lastActive});

/// The users' records, at `users/{email}`.
class UserRepository {
  UserRepository({FirebaseFirestore? firestore}) : _given = firestore;

  final FirebaseFirestore? _given;
  FirebaseFirestore get _db => _given ?? FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> _user(String email) =>
      _db.collection('users').doc(email);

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

  /// Writes only what is at [path] inside the record, such as one day of a map.
  Future<void> updateEntry(String email, List<String> path, Object? value) =>
      _user(email).update({FieldPath(path): value});

  Future<void> saveStreak(String email, Streak streak) => _user(email).update({
        'currentStreak': streak.current,
        'longestStreak': streak.longest,
        'lastActiveDate': streak.lastActive,
      });

  // --- Account deletion -----------------------------------------------------

  /// Deletes the record, with the tasks that older versions of the app stored.
  Future<void> deleteAll(String email) async {
    while (true) {
      final tasks = await _user(email)
          .collection('totalTask')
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
