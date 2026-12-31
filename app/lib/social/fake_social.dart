import 'dart:async';

import 'package:tend_domain/tend_domain.dart';

import '../data/store.dart';
import 'social_model.dart';
import 'social_server.dart';

/// The social side with no server, for tests and for Chrome (delivery step
/// 18): the server's rules for invites and pairings (as in `0300_rules`)
/// kept in memory, and the received rows they make, as a pull would bring
/// them. The other person is played by [partnerJoins] and [partnerDid].
class FakeSocial implements SocialServer, SocialSource, SocialSync {
  FakeSocial({
    this.me = 'local',
    this.myName = 'You',
    this.signedIn = true,
    this.store,
  });

  /// The phone's own data, where a round brings a Shared item the person
  /// joined, as a pull would. Null when a test joins none.
  final TendStore? store;

  /// The person on this phone.
  final String me;
  final String myName;

  /// Whether the phone is signed in; sharing needs it.
  bool signedIn;

  /// Set to make every call fail as with no network.
  bool offline = false;

  /// Items whose upload has not gone through yet.
  final notUploaded = <String>{};

  /// Every call made, by name, for tests.
  final calls = <String>[];

  final _people = <String, Person>{};
  final _pairings = <String, Pairing>{};
  final _members = <PairingMember>[];
  final _partnerItems = <String, Item>{};
  final _entries = <Entry>[];
  final _cheers = <Cheer>[];
  final _invites = <String, _Invite>{};
  final _itemMembers = <ItemMember>[];

  /// Shared items joined and not pulled yet, with the person's reminders.
  final _arriving = <(Item, List<Reminder>)>[];

  /// The person's own items an invite made Shared, not pulled yet.
  final _madeShared = <String>{};

  /// Shared items the person left, gone from the phone with the next round.
  final _left = <String>{};
  int _n = 0;
  DateTime Function() clock = DateTime.now;

  String _id(String kind) => '$kind-${++_n}';

  // ---- SocialSource and SocialSync ---------------------------------------

  @override
  Future<SocialData> load() async => SocialData(
    people: [
      Person(id: me, displayName: myName),
      ..._people.values,
    ],
    pairings: [..._pairings.values],
    pairingMembers: [..._members],
    itemMembers: [..._itemMembers],
    partnerItems: [..._partnerItems.values],
    sharedEntries: [..._entries],
    cheers: [..._cheers],
  );

  @override
  Future<void> addCheer(Cheer cheer) async {
    calls.add('addCheer');
    if (!signedIn) throw StateError('a cheer is sent only while signed in');
    if (_cheers.any((c) => c.id == cheer.id)) return;
    _cheers.add(cheer);
  }

  @override
  Future<String?> account() async => signedIn ? me : null;

  /// Holds a [round] up until it completes, as a slow network does.
  Completer<void>? hold;

  @override
  Future<void> round() async {
    calls.add('round');
    await hold?.future;
    if (offline) return;
    notUploaded.clear();
    if (store case final MemoryStore memory) {
      memory
        ..others = [..._entries]
        ..members = [..._itemMembers];
    }
    for (final id in _left) {
      await store!.purgeItem(id, userId: me);
    }
    _left.clear();
    if (_arriving.isEmpty && _madeShared.isEmpty) return;
    final data = await store!.load();
    await store!.save(
      data.copyWith(
        items: [
          for (final i in data.items)
            _madeShared.contains(i.id)
                ? Item.fromRow({...i.toRow(), 'mode': ItemMode.shared.wire})
                : i,
          for (final (i, _) in _arriving)
            i.copyWith(versions: const [], events: const []),
        ],
        versions: [
          ...data.versions,
          for (final (i, _) in _arriving) ...i.versions,
        ],
        reminders: [
          ...data.reminders,
          for (final (_, reminders) in _arriving) ...reminders,
        ],
      ),
    );
    _arriving.clear();
    _madeShared.clear();
  }

  @override
  Future<bool> uploaded(String itemId) async =>
      !offline && !notUploaded.contains(itemId);

  // ---- SocialServer ------------------------------------------------------

  void _check() {
    if (offline) throw const SocialError(SocialFailure.offline);
    if (!signedIn) throw const SocialError(SocialFailure.signedOut);
  }

  PairingMember? _activeFor(String itemId) {
    for (final m in _members) {
      if (m.itemId == itemId && m.active) return m;
    }
    return null;
  }

  List<PairingMember> _activeIn(String pairingId) => [
    for (final m in _members)
      if (m.pairingId == pairingId && m.active) m,
  ];

  @override
  Future<String> createInvite(
    String itemId,
    InviteKind kind, {
    PairGoal? goal,
  }) async {
    calls.add('create_invite');
    _check();
    if (notUploaded.contains(itemId)) {
      throw const SocialError(SocialFailure.refused, 'not uploaded');
    }
    if (kind == InviteKind.together) {
      final existing = _activeFor(itemId);
      if (existing == null) {
        final p = Pairing(id: _id('pairing'), goal: goal, createdAt: clock());
        _pairings[p.id] = p;
        _members.add(
          PairingMember(
            id: _id('pm'),
            pairingId: p.id,
            userId: me,
            itemId: itemId,
            joinedAt: clock(),
          ),
        );
      } else if (_activeIn(existing.pairingId).length >= 2) {
        throw const SocialError(SocialFailure.notAvailable);
      }
    } else if (!_itemMembers.any((m) => m.itemId == itemId)) {
      _itemMembers.add(_member(itemId, me, MemberRole.creator));
      if (store != null) _madeShared.add(itemId);
    }
    final token = _id('invite');
    _invites[token] = _Invite(kind, itemId, me, null);
    return token;
  }

  /// The kind of invite [token] is, for tests; null for no such invite.
  InviteKind? kindOfInvite(String token) => _invites[token]?.kind;

  @override
  Future<InvitePreview> invitePreview(String token) async {
    calls.add('invite_preview');
    if (offline) throw const SocialError(SocialFailure.offline);
    final i = _invites[token];
    if (i == null) return InvitePreview.unknown;
    final state = i.usedBy != null
        ? InviteState.used
        : i.from == me
        ? InviteState.own
        : InviteState.open;
    final item = i.item;
    return InvitePreview(
      state: state,
      kind: i.kind,
      inviterName: _people[i.from]?.displayName,
      itemName: item?.name,
      colour: item?.colour,
      icon: item?.icon,
      presetId: item?.presetId,
      schedule: item?.versions.last.schedule,
      tracks: item?.versions.last.tracks,
      goal: i.goal,
      turns: item == null ? null : turnStartOf(item)?.first != null,
    );
  }

  @override
  Future<void> acceptInvite(String token, {String? copyItemId}) async {
    calls.add('accept_invite');
    _check();
    final i = _invites[token];
    if (i == null || i.usedBy != null || i.from == me) {
      throw const SocialError(SocialFailure.inviteClosed);
    }
    if (i.kind == InviteKind.together) {
      if (copyItemId == null || notUploaded.contains(copyItemId)) {
        throw const SocialError(SocialFailure.refused, 'copy not uploaded');
      }
      final theirs = _activeFor(i.itemId);
      if (theirs == null) {
        throw const SocialError(SocialFailure.notAvailable);
      }
      _members.add(
        PairingMember(
          id: _id('pm'),
          pairingId: theirs.pairingId,
          userId: me,
          itemId: copyItemId,
          joinedAt: clock(),
        ),
      );
    } else {
      _itemMembers.add(_member(i.itemId, me, MemberRole.member));
      _arriving.add((
        i.item!,
        [
          // The inviter's, copied as the person's own (TX90).
          for (final r in i.reminders)
            Reminder(
              id: _id('reminder'),
              itemId: i.itemId,
              rule: r.rule,
              repeat: r.repeat,
              onlyIfUnmet: r.onlyIfUnmet,
              snooze: r.snooze,
              updatedAt: clock(),
            ),
        ],
      ));
    }
    i.usedBy = me;
  }

  @override
  Future<void> leavePairing(String pairingId) async {
    calls.add('leave_pairing');
    _check();
    if (!_activeIn(pairingId).any((m) => m.userId == me)) {
      throw const SocialError(SocialFailure.refused, 'not in this pairing');
    }
    _endPairing(pairingId);
  }

  @override
  Future<void> leaveItem(String itemId) async {
    calls.add('leave_item');
    _check();
    final n = _itemMembers.indexWhere(
      (m) => m.itemId == itemId && m.userId == me && m.active,
    );
    if (n < 0 || _itemMembers[n].role != MemberRole.member) {
      throw const SocialError(SocialFailure.refused, 'not a member');
    }
    _itemMembers.removeAt(n);
    _left.add(itemId);
  }

  void _endPairing(String pairingId) {
    for (var k = 0; k < _members.length; k++) {
      final m = _members[k];
      if (m.pairingId == pairingId && m.active) {
        _members[k] = PairingMember(
          id: m.id,
          pairingId: m.pairingId,
          userId: m.userId,
          itemId: m.itemId,
          joinedAt: m.joinedAt,
          leftAt: clock(),
        );
      }
    }
  }

  // ---- The other person --------------------------------------------------

  /// [name] accepts the invite to [pairingId] with their own copy of
  /// [item]. Returns their id.
  String partnerJoins(String pairingId, Item item, {String name = 'Sam'}) {
    final id = _personNamed(name);
    final copy = _copyOf(item, by: id);
    _partnerItems[copy.id] = copy;
    _members.add(
      PairingMember(
        id: _id('pm'),
        pairingId: pairingId,
        userId: id,
        itemId: copy.id,
        joinedAt: clock(),
      ),
    );
    for (final inv in _invites.values) {
      if (inv.kind == InviteKind.together && inv.usedBy == null) {
        final m = _activeFor(inv.itemId);
        if (m?.pairingId == pairingId) inv.usedBy = id;
      }
    }
    return id;
  }

  /// The partner of [pairingId] did their copy on [day].
  void partnerDid(String pairingId, LocalDate day) {
    final m = _activeIn(pairingId).firstWhere((m) => m.userId != me);
    _entries.add(
      Entry(
        id: _id('entry'),
        userId: m.userId,
        deviceId: '',
        itemId: m.itemId,
        op: EntryOp.complete,
        occurredOn: day,
        recordedAt: clock(),
        tz: 'UTC',
        visibility: EntryVisibility.shared,
        idempotencyKey: _id('key'),
      ),
    );
  }

  /// The partner of [pairingId] cheers this phone's person on (SO11).
  void partnerCheers(String pairingId) {
    final m = _activeIn(pairingId).firstWhere((m) => m.userId != me);
    _cheers.add(
      Cheer(
        id: _id('cheer'),
        pairingId: pairingId,
        fromUserId: m.userId,
        toUserId: me,
        sentAt: clock(),
      ),
    );
  }

  /// The partner of [pairingId] leaves (SO10): the pair ends for both.
  void partnerLeaves(String pairingId) => _endPairing(pairingId);

  /// [name] invites this phone's person to do [item] together. Returns the
  /// token, as a link would carry it.
  String inviteFrom(String name, Item item, {PairGoal? goal}) {
    final id = _personNamed(name);
    final theirs = _copyOf(item, by: id);
    final pairing = Pairing(id: _id('pairing'), goal: goal, createdAt: clock());
    _pairings[pairing.id] = pairing;
    _partnerItems[theirs.id] = theirs;
    _members.add(
      PairingMember(
        id: _id('pm'),
        pairingId: pairing.id,
        userId: id,
        itemId: theirs.id,
        joinedAt: clock(),
      ),
    );
    final token = _id('invite');
    _invites[token] = _Invite(InviteKind.together, theirs.id, id, goal)
      ..item = theirs;
    return token;
  }

  /// [name] accepts the shared invite to this phone's item [itemId].
  /// Returns their id.
  String memberJoins(String itemId, {String name = 'Sam'}) {
    final id = _personNamed(name);
    _itemMembers.add(_member(itemId, id, MemberRole.member));
    for (final inv in _invites.values) {
      if (inv.kind == InviteKind.shared && inv.itemId == itemId) {
        inv.usedBy ??= id;
      }
    }
    return id;
  }

  /// The member [userId] did the shared [itemId] on [day]. It reaches the
  /// phone's store with the next [round], as a pull would bring it.
  void memberDid(
    String userId,
    String itemId,
    LocalDate day, {
    DateTime? recordedAt,
  }) => _entries.add(
    Entry(
      id: _id('entry'),
      userId: userId,
      deviceId: '',
      itemId: itemId,
      op: EntryOp.complete,
      occurredOn: day,
      recordedAt: recordedAt ?? clock(),
      tz: 'UTC',
      visibility: EntryVisibility.shared,
      idempotencyKey: _id('key'),
    ),
  );

  /// [name] invites this phone's person to share [item] (12.2), with
  /// [reminders] the ones [name] has on it. With [turns] it is taken in
  /// turns, [name] first. Returns the token.
  String sharedInviteFrom(
    String name,
    Item item, {
    List<Reminder> reminders = const [],
    bool turns = false,
  }) {
    final id = _personNamed(name);
    var theirs = _copyOf(item, by: id, mode: ItemMode.shared);
    if (turns) {
      theirs = theirs.copyWith(
        versions: [
          for (final v in theirs.versions)
            v.copyWith(
              extra: {
                ItemVersion.turnsKey: TurnStart(
                  first: id,
                  on: v.effectiveFrom,
                  at: clock(),
                ).toJson(),
              },
            ),
        ],
      );
    }
    _itemMembers.add(_member(theirs.id, id, MemberRole.creator));
    final token = _id('invite');
    _invites[token] = _Invite(InviteKind.shared, theirs.id, id, null)
      ..item = theirs
      ..reminders = reminders;
    return token;
  }

  ItemMember _member(String itemId, String userId, MemberRole role) =>
      ItemMember(
        id: '$itemId:$userId',
        itemId: itemId,
        userId: userId,
        role: role,
        joinedAt: clock(),
      );

  String _personNamed(String name) {
    for (final p in _people.values) {
      if (p.displayName == name) return p.id;
    }
    final id = _id('person');
    _people[id] = Person(id: id, displayName: name);
    return id;
  }

  Item _copyOf(
    Item item, {
    required String by,
    ItemMode mode = ItemMode.together,
  }) {
    final id = _id('item');
    return Item(
      id: id,
      name: item.name,
      timezone: item.timezone,
      mode: mode,
      createdBy: by,
      createdAt: clock(),
      presetId: item.presetId,
      colour: item.colour,
      icon: item.icon,
      versions: [
        for (final v in item.versions)
          ItemVersion(
            id: _id('version'),
            itemId: id,
            effectiveFrom: v.effectiveFrom,
            tracks: v.tracks,
            schedule: v.schedule,
            createdAt: clock(),
            createdBy: by,
          ),
      ],
    );
  }
}

class _Invite {
  _Invite(this.kind, this.itemId, this.from, this.goal);
  final InviteKind kind;
  final String itemId;
  final String from;
  final PairGoal? goal;
  String? usedBy;
  Item? item;

  /// The inviter's reminders on [item], for a Shared invite.
  List<Reminder> reminders = const [];
}
