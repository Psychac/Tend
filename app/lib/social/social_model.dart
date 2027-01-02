import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tend_data/tend_data.dart' show OutboxChange, SyncStatus;
import 'package:tend_domain/tend_domain.dart' as domain show lately;
import 'package:tend_domain/tend_domain.dart' hide lately;
import 'package:uuid/uuid.dart';

import '../platform/config.dart';
import '../state/controller.dart';
import 'account_controls.dart';
import 'social_server.dart';

/// What the social model needs from sync (tech spec 9.6, 9.10).
abstract class SocialSync {
  /// The signed-in account, or null.
  Future<String?> account();

  /// One sync round: it uploads what is waiting, pulls, and refreshes the
  /// session under the lease (9.9), so a call right after it is signed in.
  Future<void> round();

  /// Whether nothing of [itemId] is waiting to be uploaded.
  Future<bool> uploaded(String itemId);
}

/// The received tables, read (tech spec 9.2), and the one social row the
/// phone writes: a cheer (SO11).
abstract class SocialSource {
  Future<SocialData> load();

  /// Records [cheer] and queues it to upload.
  Future<void> addCheer(Cheer cheer);
}

/// A sign-in whose code has been emailed and not typed in yet. Kept on the
/// phone, because Android may close Tend while the person is in their email
/// (seen 30 Dec 2026).
class PendingSignIn {
  const PendingSignIn({
    required this.name,
    required this.email,
    required this.sentAt,
    this.reopen = true,
  });

  /// Null when [raw] cannot be read: the person asks for a new code.
  static PendingSignIn? fromJson(String raw) {
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      return PendingSignIn(
        name: j['name'] as String,
        email: j['email'] as String,
        sentAt: DateTime.parse(j['sentAt'] as String),
        reopen: j['reopen'] as bool,
      );
    } on Object {
      return null;
    }
  }

  final String name;
  final String email;
  final DateTime sentAt;

  /// Whether the next start opens the code screen: not once the person has
  /// closed it themselves.
  final bool reopen;

  /// How long the server takes a code (supabase/README.md).
  static const codeLasts = Duration(hours: 1);

  String toJson() => jsonEncode({
    'name': name,
    'email': email,
    'sentAt': sentAt.toUtc().toIso8601String(),
    'reopen': reopen,
  });
}

/// What the social model keeps on the phone between starts: invites opened
/// and not answered yet (with the copy made for one, if any), when the
/// People tab was last looked at, and a sign-in waiting for its code.
abstract class SocialPrefs {
  Future<Map<String, String?>> invites();
  Future<void> setInvites(Map<String, String?> invites);
  Future<DateTime?> seenAt();
  Future<void> setSeenAt(DateTime at);
  Future<PendingSignIn?> signIn();
  Future<void> setSignIn(PendingSignIn? pending);
}

class MemorySocialPrefs implements SocialPrefs {
  Map<String, String?> saved = {};
  DateTime? seen;

  @override
  Future<Map<String, String?>> invites() async => {...saved};
  @override
  Future<void> setInvites(Map<String, String?> invites) async =>
      saved = {...invites};
  @override
  Future<DateTime?> seenAt() async => seen;
  @override
  Future<void> setSeenAt(DateTime at) async => seen = at;
  PendingSignIn? pending;
  @override
  Future<PendingSignIn?> signIn() async => pending;
  @override
  Future<void> setSignIn(PendingSignIn? pending) async =>
      this.pending = pending;
}

class SharedPrefsSocialPrefs implements SocialPrefs {
  const SharedPrefsSocialPrefs();
  static const _invites = 'tend.invites_waiting';
  static const _seen = 'tend.people_seen_at';
  static const _signIn = 'tend.sign_in_waiting';

  @override
  Future<PendingSignIn?> signIn() async {
    final raw = (await SharedPreferences.getInstance()).getString(_signIn);
    return raw == null ? null : PendingSignIn.fromJson(raw);
  }

  @override
  Future<void> setSignIn(PendingSignIn? pending) async {
    final prefs = await SharedPreferences.getInstance();
    await (pending == null
        ? prefs.remove(_signIn)
        : prefs.setString(_signIn, pending.toJson()));
  }

  @override
  Future<Map<String, String?>> invites() async {
    final raw = (await SharedPreferences.getInstance()).getString(_invites);
    if (raw == null) return {};
    return (jsonDecode(raw) as Map).cast<String, String?>();
  }

  @override
  Future<void> setInvites(Map<String, String?> invites) async =>
      (await SharedPreferences.getInstance()).setString(
        _invites,
        jsonEncode(invites),
      );

  @override
  Future<DateTime?> seenAt() async {
    final raw = (await SharedPreferences.getInstance()).getString(_seen);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  @override
  Future<void> setSeenAt(DateTime at) async =>
      (await SharedPreferences.getInstance()).setString(
        _seen,
        at.toUtc().toIso8601String(),
      );
}

/// The invite token in [text]: a pasted code, or a link that carries it
/// (`.../i/<token>`, or `?invite=<token>`). Null if there is none.
String? parseInviteToken(String text) {
  final t = text.trim();
  if (t.isEmpty) return null;
  final valid = RegExp(r'^[A-Za-z0-9_-]{6,}$');
  if (valid.hasMatch(t)) return t;
  // The whole shared message, pasted: the link inside it.
  final inText = RegExp(
    r'https?://\S*?(?:/i/|[?&](?:invite|token)=)([A-Za-z0-9_-]{6,})',
  ).firstMatch(t);
  if (inText != null) return inText[1];
  final uri = Uri.tryParse(t);
  if (uri == null) return null;
  final fromQuery =
      uri.queryParameters['invite'] ?? uri.queryParameters['token'];
  if (fromQuery != null && valid.hasMatch(fromQuery)) return fromQuery;
  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  if (segments.isNotEmpty && valid.hasMatch(segments.last)) {
    return segments.last;
  }
  return null;
}

/// An invite opened and not answered yet (UX 3.9: People tab).
class WaitingInvite {
  const WaitingInvite(this.token, this.preview);
  final String token;
  final InvitePreview preview;
}

/// The social side of the app (domain 12, tech spec 9.10, UX 3.9): what the
/// People tab, the Together item and the invite screens read, and what they
/// do. Rows come from [source], calls go to [server], and every call that
/// needs the person's item on the server first runs a sync round.
class SocialModel extends ChangeNotifier {
  SocialModel({
    required this.controller,
    required this.source,
    required this.server,
    required this.sync,
    required this.prefs,
    this.controls = const NoServerAccountControls(),
    this.uploadTries = 4,
    this.retryWait = const Duration(seconds: 2),
    this.inviteSite = TendConfig.defaultInviteSite,
    String Function()? newId,
  }) : newId = newId ?? const Uuid().v4 {
    _statuses = controls.statuses.listen((_) => notifyListeners());
  }

  final TendController controller;
  final SocialSource source;
  final SocialServer server;
  final SocialSync sync;
  final SocialPrefs prefs;

  /// Ids for the rows the model writes (cheers).
  final String Function() newId;

  /// Signing in and the state of sync (9.9, TX48, TX85).
  final AccountControls controls;
  StreamSubscription<SyncStatus>? _statuses;

  /// Where invite links point: the build's [TendConfig.inviteSite].
  final String inviteSite;

  /// Rounds to try before saying an item could not be uploaded (offline),
  /// and the wait between them (another isolate may hold the lease).
  final int uploadTries;
  final Duration retryWait;

  SocialData _data = SocialData.empty;
  String? _account;
  final _waiting = <String, InvitePreview>{};
  DateTime? _seenAt;

  SocialData get data => _data;

  /// The signed-in account, or null: sharing needs one (UX 3.9 step 3).
  String? get account => _account;
  bool get signedIn => _account != null;

  /// The person as the received rows name them.
  String get me => _account ?? controller.userId;

  /// Reads the received rows again: at start and after a pull.
  Future<void> load() async {
    _account = await sync.account();
    _data = await source.load();
    _seenAt ??= await prefs.seenAt();
    await (_signInRead ??= _readSignIn());
    notifyListeners();
  }

  /// Reads the invites opened earlier again, dropping any that closed.
  /// Needs the network; without it, the ones known stay.
  Future<void> loadWaiting() async {
    final saved = await prefs.invites();
    for (final token in [...saved.keys]) {
      try {
        final p = await server.invitePreview(token);
        if (p.canJoin) {
          _waiting[token] = p;
        } else {
          _waiting.remove(token);
          saved.remove(token);
        }
      } on SocialError {
        // Offline: keep it, and look again later.
      }
    }
    await prefs.setInvites(saved);
    notifyListeners();
  }

  @override
  void dispose() {
    _statuses?.cancel();
    super.dispose();
  }

  // ---- Account and sync (9.9, TX48, TX85) -----------------------------------

  /// Whether this build can share at all (TX63).
  bool get hasServer => controls.hasServer;

  SyncStatus get syncStatus => controls.status;

  PendingSignIn? _pendingSignIn;
  Future<void>? _signInRead;

  Future<void> _readSignIn() async {
    final kept = await prefs.signIn();
    _pendingSignIn ??= kept;
    // Neither the name nor the address stays longer than it is of use. Once
    // signed in it is of use to [finishSignIn].
    if (kept != null && !signedIn && pendingSignIn == null) {
      await _setPending(null);
    }
  }

  /// The sign-in waiting for its code, or null: none, or the code has run
  /// out, or the person is signed in.
  PendingSignIn? get pendingSignIn {
    final p = _pendingSignIn;
    if (p == null || signedIn) return null;
    final age = controller.now.difference(p.sentAt);
    return age < PendingSignIn.codeLasts ? p : null;
  }

  Future<void> _setPending(PendingSignIn? pending) {
    _pendingSignIn = pending;
    return prefs.setSignIn(pending);
  }

  /// Emails a code to [email], and remembers that it did until the code is
  /// used. Throws [SignInError]; when that is [SignInFailure.tooSoon], a
  /// code is already on its way, which is remembered too.
  Future<void> sendCode(String email, {required String displayName}) async {
    final to = email.trim();
    var sentAt = controller.now;
    SignInError? tooSoon;
    try {
      await controls.sendCode(to);
    } on SignInError catch (e) {
      if (e.failure != SignInFailure.tooSoon) rethrow;
      tooSoon = e;
      final before = pendingSignIn;
      if (before != null && before.email == to) sentAt = before.sentAt;
    }
    await _setPending(
      PendingSignIn(name: displayName.trim(), email: to, sentAt: sentAt),
    );
    if (tooSoon != null) throw tooSoon;
  }

  /// The person closed the sign-in screen: the code still works if they go
  /// back to it, but the next start does not open it.
  Future<void> closeSignIn() async {
    final p = pendingSignIn;
    if (p == null) return;
    await _setPending(
      PendingSignIn(
        name: p.name,
        email: p.email,
        sentAt: p.sentAt,
        reopen: false,
      ),
    );
  }

  /// "Use a different email".
  Future<void> forgetSignIn() => _setPending(null);

  /// Signs in with the emailed [code]: the phone's data becomes the
  /// account's (TX49) and is uploaded. Throws [SignInError].
  Future<void> signIn(
    String email,
    String code, {
    required String displayName,
  }) async {
    final name = displayName.trim();
    final named = await controls.verify(
      email.trim(),
      code.trim(),
      displayName: name,
    );
    await _setPending(
      named
          ? null
          : PendingSignIn(
              name: name,
              email: email.trim(),
              sentAt: controller.now,
              reopen: false,
            ),
    );
    await load();
  }

  /// At start, after [load]: finishes a sign-in that was cut off after its
  /// code was accepted, or whose name has not reached the server (9.9). What
  /// cannot be done now is tried at the next start.
  Future<void> finishSignIn() async {
    if (!signedIn) return;
    try {
      final done = await controls.finishSignIn(
        displayName: _pendingSignIn?.name,
      );
      if (done && _pendingSignIn != null) await _setPending(null);
    } on Object catch (e) {
      debugPrint('tend/account: sign-in not finished: ${e.runtimeType}');
    }
    await load();
  }

  /// Signs out: sync stops, and the data and unsent changes stay (TX86).
  Future<void> signOut() async {
    await controls.signOut();
    await _setPending(null);
    await load();
  }

  /// Erases this phone's data so another account can sign in (TX86).
  Future<void> eraseThisPhone() async {
    await controls.eraseThisPhone();
    await _setPending(null);
    await load();
  }

  Future<List<OutboxChange>> refused() => controls.refused();

  Future<void> retryRefused() async {
    await controls.retryRefused();
    notifyListeners();
  }

  Future<void> keepRefusedHere() async {
    await controls.keepRefusedHere();
    notifyListeners();
  }

  // ---- What the screens read ----------------------------------------------

  /// [item] as a Together item, or null (SO7). Worked out once per item
  /// until the social data, the entries, the items or the day change: every
  /// tile asks on every build (QS99).
  TogetherView? together(Item item) {
    final key = (_data, controller.data.entries, controller.items);
    final today = controller.today;
    final memo = _together;
    if (!identical(memo.key.$1, key.$1) ||
        !identical(memo.key.$2, key.$2) ||
        !identical(memo.key.$3, key.$3) ||
        memo.today != today) {
      _together = (key: key, today: today, views: {});
    }
    final views = _together.views;
    if (views.containsKey(item.id)) return views[item.id];
    return views[item.id] = togetherView(
      me: me,
      item: item,
      entries: controller.reads.entriesOf(item),
      social: _data,
      today: today,
      view: controller.reads.viewFor(item),
      settings: controller.settings,
    );
  }

  ({
    (SocialData, List<Entry>, List<Item>) key,
    LocalDate? today,
    Map<String, TogetherView?> views,
  })
  _together = (
    key: (SocialData.empty, const [], const []),
    today: null,
    views: {},
  );

  /// [item] as a Shared item, or null (12.2).
  SharedView? shared(Item item) =>
      sharedView(me: me, item: item, social: _data);

  /// Every Together item, for the People tab and Today's tiles.
  List<TogetherView> get togetherItems => [
    for (final i in controller.items) ?together(i),
  ];

  /// Every Shared item in use, for the People tab: not the archived ones, nor
  /// a one-off finished before today.
  List<SharedView> get sharedItems => [
    for (final i in controller.reads.activeItems)
      if (shared(i) case final v?)
        if (controller.reads.viewFor(i) case final view
            when !view.done || view.lastDone == controller.today)
          v,
  ];

  /// What people did lately, built once per change of the social data or
  /// the items (QS57): [hasNew] asks on every notify.
  List<LatelyLine> get lately {
    final key = (_data, controller.items);
    final hit = _lately;
    if (hit != null &&
        identical(hit.$1.$1, key.$1) &&
        identical(hit.$1.$2, key.$2)) {
      return hit.$2;
    }
    final lines = domain.lately(
      social: _data,
      myItems: controller.items,
      me: me,
      dayOf: controller.dayOf,
    );
    _lately = (key, lines);
    return lines;
  }

  ((SocialData, List<Item>), List<LatelyLine>)? _lately;

  List<Person> get people => _data.peopleOf(me);

  List<WaitingInvite> get waiting => [
    for (final MapEntry(:key, :value) in _waiting.entries)
      WaitingInvite(key, value),
  ];

  /// Whether the People tab has something new: an invite waiting, or someone
  /// did something since the tab was last looked at.
  bool get hasNew {
    if (_waiting.isNotEmpty) return true;
    // The person's own cheers are not news to them.
    final newest = lately
        .where((l) => l.personId != me)
        .firstOrNull
        ?.recordedAt;
    return newest != null && (_seenAt == null || newest.isAfter(_seenAt!));
  }

  /// The People tab was looked at.
  Future<void> markSeen() async {
    _seenAt = controller.now;
    await prefs.setSeenAt(_seenAt!);
    notifyListeners();
  }

  // ---- What the screens do ------------------------------------------------

  /// An invite for [item] (UX 3.9, Add someone step 4). Uploads the item
  /// first, since the server only invites to items it has. Returns the
  /// token for the link. With [turns], a Shared item is taken in turns.
  Future<String> invite(
    Item item, {
    InviteKind kind = InviteKind.together,
    PairGoal? goal,
    bool turns = false,
  }) async {
    _requireAccount();
    // Said before it is uploaded, so the invite can tell (SO3a). The one who
    // invites goes first.
    if (kind == InviteKind.shared &&
        turns != (turnStartOf(item)?.first != null)) {
      await controller.setTurns(item, first: turns ? me : null);
    }
    await _upload(item.id);
    final token = await server.createInvite(item.id, kind, goal: goal);
    await _refresh();
    return token;
  }

  /// Looks at the invite in [text] (a code or a link) and, while it is
  /// open, keeps it among the waiting ones.
  Future<(String, InvitePreview)> open(String text) async {
    final token = parseInviteToken(text);
    if (token == null) return ('', InvitePreview.unknown);
    final p = await server.invitePreview(token);
    if (p.canJoin) {
      _waiting[token] = p;
      final saved = await prefs.invites();
      saved.putIfAbsent(token, () => null);
      await prefs.setInvites(saved);
      notifyListeners();
    }
    return (token, p);
  }

  /// Not now: the invite goes, and the other person is told nothing.
  Future<void> notNow(String token) async {
    _waiting.remove(token);
    final saved = await prefs.invites()
      ..remove(token);
    await prefs.setInvites(saved);
    notifyListeners();
  }

  /// Joins through [token] (tech spec 9.10). For Together it makes the
  /// person's own copy, uploads it, then joins with it; the copy is kept
  /// for the invite, so trying again never makes a second one. For Shared
  /// nothing is made here: the server adds the person to the item with
  /// their own copy of the inviter's reminders (TX90), and the round after
  /// brings both. Returns the copy's id (Together), or null (Shared).
  Future<String?> join(String token) async {
    _requireAccount();
    final p = _waiting[token] ?? await server.invitePreview(token);
    if (!p.canJoin) throw const SocialError(SocialFailure.inviteClosed);

    String? copyId;
    if (p.kind == InviteKind.together) {
      final saved = await prefs.invites();
      copyId = saved[token];
      if (copyId == null || controller.reads.itemById(copyId) == null) {
        final copy = await controller.addItem(
          name: p.itemName!,
          schedule: p.schedule!,
          tracks: p.tracks,
          presetId: p.presetId,
          colour: p.colour,
          icon: p.icon,
        );
        if (copy == null) {
          throw const SocialError(SocialFailure.refused, 'copy refused');
        }
        copyId = copy.id;
        saved[token] = copyId;
        await prefs.setInvites(saved);
      }
      await _upload(copyId);
    }
    await server.acceptInvite(token, copyItemId: copyId);
    _waiting.remove(token);
    final saved = await prefs.invites()
      ..remove(token);
    await prefs.setInvites(saved);
    await _refresh();
    return copyId;
  }

  /// Cheers the partner of [view] on (SO11): it is kept here at once, shown
  /// in Lately, and uploaded in the background; the server wakes the
  /// partner's phone (TX45a). Works offline: it waits in the outbox.
  Future<void> cheer(TogetherView view) async {
    _requireAccount();
    final partner = view.partnerId;
    if (partner == null) {
      throw const SocialError(SocialFailure.refused, 'no partner yet');
    }
    await source.addCheer(
      Cheer(
        id: newId(),
        pairingId: view.pairing.id,
        fromUserId: me,
        toUserId: partner,
        sentAt: controller.now,
      ),
    );
    await load();
    unawaited(sync.round().catchError((Object _) {}));
  }

  /// Leaves a Together pair quietly (SO2, SO10): both copies become the
  /// person's own again, with their history.
  Future<void> leave(TogetherView view) async {
    _requireAccount();
    await sync.round(); // a fresh session, under the lease (9.9)
    await server.leavePairing(view.pairing.id);
    await _refresh();
  }

  /// Leaves a Shared item (SO2): it goes from this phone, and what the
  /// person did stays in the others' history. What they did last is
  /// uploaded first, since leaving drops what is still waiting (TX80).
  Future<void> leaveShared(Item item) async {
    _requireAccount();
    await _upload(item.id);
    await server.leaveItem(item.id);
    await _refresh();
  }

  void _requireAccount() {
    if (!signedIn) throw const SocialError(SocialFailure.signedOut);
  }

  /// Runs rounds until nothing of [itemId] waits to be uploaded.
  Future<void> _upload(String itemId) async {
    for (var i = 0; i < uploadTries; i++) {
      if (i > 0) await Future<void>.delayed(retryWait);
      await sync.round();
      if (await sync.uploaded(itemId)) return;
    }
    throw const SocialError(SocialFailure.offline, 'item not uploaded');
  }

  /// After a call: pull what it changed, and read it.
  Future<void> _refresh() async {
    await sync.round();
    await controller.load();
    await load();
  }
}
