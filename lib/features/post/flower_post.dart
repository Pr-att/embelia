import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:embelia/features/account/auth_service.dart';
import 'package:embelia/features/health/streak.dart';

/// What can be written on a flower. Only its number is stored, so nobody can
/// send anything unkind. Add new ones at the end.
const flowerNotes = [
  'Thinking of you',
  'Good morning',
  'Drink some water',
  'Call me tonight',
  'Sleep well',
  'Proud of you',
];

typedef SentFlower = ({int kind, String note, DateTime day});

/// Someone to exchange flowers with. Until they enter the code, [name] is null.
class Friend {
  const Friend({required this.code, this.name, this.flower});
  final String code;
  final String? name;

  /// The last flower they sent.
  final SentFlower? flower;
}

/// Flowers between two people. They share one document, `pairs/{code}`, which
/// holds their names and the last flower of each. No email address and nothing
/// about health is in it, and either of them can delete it.
// ponytail: no notification when a flower arrives, it shows when the app is
// opened. That takes a server, and on iPhone a paid Apple account.
class FlowerPost {
  FlowerPost(this._auth, {FirebaseFirestore? firestore}) : _given = firestore;

  final AuthService _auth;
  final FirebaseFirestore? _given;
  FirebaseFirestore get _db => _given ?? FirebaseFirestore.instance;
  CollectionReference<Map<String, dynamic>> get _pairs =>
      _db.collection('pairs');

  Query<Map<String, dynamic>> get _mine =>
      _pairs.where('members', arrayContains: _auth.uid);

  Stream<List<Friend>> friends() {
    final me = _auth.uid;
    return _mine.snapshots().map((s) => [
          for (final d in s.docs) friendFrom(d.id, d.data(), me: me)
        ]..sort((a, b) => (a.name ?? '~').compareTo(b.name ?? '~')));
  }

  static Friend friendFrom(String code, Map<String, dynamic> pair,
      {required String me}) {
    final other =
        [...?pair['members'] as List?].where((m) => m != me).firstOrNull;
    if (other == null) return Friend(code: code);
    return Friend(
      code: code,
      name: '${(pair['names'] as Map?)?[other] ?? 'A friend'}',
      flower: switch ((pair['flowers'] as Map?)?[other]) {
        {
          'kind': final int kind,
          'note': final int note,
          'day': final String day
        } =>
          (
            kind: kind.clamp(0, 4),
            // A newer version of the app may know more of them.
            note: note >= 0 && note < flowerNotes.length
                ? flowerNotes[note]
                : flowerNotes.first,
            day: DateTime.tryParse(day) ?? DateTime(2000),
          ),
        _ => null,
      },
    );
  }

  /// What friends see. Never the start of the email address, which stands in for a missing name
  /// elsewhere in the app.
  String get name => _auth.name.isEmpty || _auth.name.contains('@')
      ? 'A friend'
      : String.fromCharCodes(_auth.displayName.runes.take(40));

  /// A code for one person. The code is all it takes to answer, so it is long
  /// enough that nobody guesses it.
  Future<String> invite() async {
    final random = Random.secure();
    // Without letters and digits that look alike.
    const letters = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final code =
        [for (var i = 0; i < 12; i++) letters[random.nextInt(32)]].join();
    await _pairs.doc(code).set({
      'members': [_auth.uid],
      'names': {_auth.uid: name},
      'flowers': <String, Object>{},
    });
    return code;
  }

  /// Answers an invitation. Returns what went wrong, or null.
  Future<String?> join(String typed) async {
    final code = typed.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
    const wrong = "That code doesn't work. Ask for a new one.";
    if (code.length != 12) return wrong;
    final me = _auth.uid;
    try {
      return await _db.runTransaction((t) async {
        final members = [
          ...?(await t.get(_pairs.doc(code))).data()?['members'] as List?
        ];
        if (members.contains(me)) {
          return members.length == 1
              ? 'That is your own code. Send it to someone.'
              : null;
        }
        t.update(_pairs.doc(code), {
          'members': [...members, me],
          'names.$me': name,
        });
        return null;
      });
    } on FirebaseException catch (e) {
      // The rules hide codes that don't exist or are already used.
      return e.code == 'permission-denied' || e.code == 'not-found'
          ? wrong
          : "We couldn't reach the server. Check your connection.";
    }
  }

  Future<void> send(Friend to, {required int kind, required int note}) =>
      _pairs.doc(to.code).update({
        'flowers.${_auth.uid}': {
          'kind': kind,
          'note': note,
          'day': dayKey(DateTime.now()),
        }
      });

  /// Ends it for both. They need a new code to send anything again.
  Future<void> remove(Friend friend) => _pairs.doc(friend.code).delete();

  /// For deleting the account.
  Future<void> removeAll() async {
    final all = await _mine.get(const GetOptions(source: Source.server));
    for (final pair in all.docs) {
      await pair.reference.delete();
    }
  }
}
