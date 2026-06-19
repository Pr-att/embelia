// ignore_for_file: public_member_api_docs, sort_constructors_first
import 'dart:convert';

class UserDataSchema {
  final String email;

  /// Legacy profile assessment (0–100). Kept and written during the migration
  /// window; [assessmentScore] is its new name.
  final int healthScore;

  /// Profile-derived assessment (0–100) — the new name for [healthScore].
  final int assessmentScore;

  /// Legacy streak counter (kept during the migration window).
  final int streak;

  /// Day-based current streak.
  final int currentStreak;

  /// Best streak ever reached.
  final int longestStreak;

  /// Last day a qualifying activity happened, `yyyy-MM-dd` (local). Null until
  /// the first activity.
  final String? lastActiveDate;

  /// Experience points (≥0); drives level.
  final int xp;

  /// Coins (≥0). Surfaced as "Coins" in the UI; the field name stays
  /// `prizeMoney` to avoid a data migration.
  final int prizeMoney;
  final String name;
  final int totalTask;
  final bool healthProfileCreated;

  UserDataSchema({
    required this.email,
    required this.healthScore,
    this.assessmentScore = 0,
    required this.streak,
    this.currentStreak = 0,
    this.longestStreak = 0,
    this.lastActiveDate,
    this.xp = 0,
    required this.prizeMoney,
    required this.name,
    required this.totalTask,
    required this.healthProfileCreated,
  });

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'email': email,
      'healthScore': healthScore, // legacy, kept during the migration window
      'assessmentScore': assessmentScore,
      'streak': streak, // legacy, kept during the migration window
      'currentStreak': currentStreak,
      'longestStreak': longestStreak,
      'lastActiveDate': lastActiveDate,
      'xp': xp,
      'prizeMoney': prizeMoney, // "Coins" in the UI
      'name': name,
      'totalTask': totalTask,
      'healthProfileCreated': healthProfileCreated,
    };
  }

  static int _clampInt(int v, int lo, int hi) =>
      v < lo ? lo : (v > hi ? hi : v);

  factory UserDataSchema.fromMap(Map<String, dynamic> map) {
    // Firestore numerics can arrive as int or double; coerce defensively.
    int readInt(String key, {int fallback = 0, bool floorZero = false}) {
      final v = (map[key] as num?)?.toInt() ?? fallback;
      return floorZero && v < 0 ? 0 : v;
    }

    final healthScore = _clampInt(readInt('healthScore'), 0, 100);
    final streak = readInt('streak', floorZero: true);
    final currentStreak = map.containsKey('currentStreak')
        ? readInt('currentStreak', floorZero: true)
        : streak;

    return UserDataSchema(
      email: (map['email'] as String?) ?? '',
      healthScore: healthScore,
      // New name defaults to the legacy value so a pre-migration doc stays
      // coherent.
      assessmentScore: _clampInt(
        map.containsKey('assessmentScore')
            ? readInt('assessmentScore')
            : healthScore,
        0,
        100,
      ),
      streak: streak,
      currentStreak: currentStreak,
      longestStreak: map.containsKey('longestStreak')
          ? readInt('longestStreak', floorZero: true)
          : currentStreak,
      lastActiveDate: map['lastActiveDate'] as String?,
      xp: readInt('xp', floorZero: true),
      prizeMoney: readInt('prizeMoney', floorZero: true),
      name: (map['name'] as String?) ?? '',
      totalTask: readInt('totalTask'),
      healthProfileCreated: (map['healthProfileCreated'] as bool?) ?? false,
    );
  }

  /// Lazy, non-destructive migration. Given the stored Firestore map for an
  /// existing user, returns the patch of NEW gamification fields to merge-write,
  /// derived from the legacy values. Returns an empty map once the doc is
  /// already migrated (gated on `assessmentScore`) so steady-state reads never
  /// write, and never overwrites existing fields.
  static Map<String, dynamic> migrationPatch(Map<String, dynamic> stored) {
    if (stored.containsKey('assessmentScore')) {
      return const <String, dynamic>{};
    }
    final s = UserDataSchema.fromMap(stored);
    return <String, dynamic>{
      'assessmentScore': s.assessmentScore,
      'xp': s.xp,
      'currentStreak': s.currentStreak,
      'longestStreak': s.longestStreak,
      'lastActiveDate': s.lastActiveDate,
    };
  }

  String toJson() => json.encode(toMap());

  factory UserDataSchema.fromJson(String source) =>
      UserDataSchema.fromMap(json.decode(source) as Map<String, dynamic>);
}
