import 'package:material_ui/material_ui.dart';

import '../../../social/account_controls.dart';
import '../../../social/social_server.dart';
import '../../kit/tokens.dart';

/// Shared pieces of the People screens (UX 3.9).

/// Two letters for [name]: "Sam" is SA, "Priya Rao" is PR.
String initialsOf(String? name) {
  final words = (name ?? '').trim().split(RegExp(r'\s+'));
  if (words.isEmpty || words.first.isEmpty) return '?';
  if (words.length > 1) {
    return (words.first[0] + words.last[0]).toUpperCase();
  }
  final w = words.first;
  return (w.length > 1 ? w.substring(0, 2) : w).toUpperCase();
}

/// A person's colour: the person themself is coral; others get one of the
/// other item colours, the same every time for the same id.
ItemLook personLook(BuildContext context, String? id, {bool me = false}) {
  if (me) return context.itemLook('coral');
  const others = ['blue', 'teal', 'violet', 'green', 'rose', 'amber'];
  final h = (id ?? '').codeUnits.fold<int>(
    7,
    (a, c) => (a * 31 + c) & 0x7fffffff,
  );
  return context.itemLook(others[h % others.length]);
}

/// A round face with initials (PeopleTab.dc.html): ME for the person.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({
    super.key,
    required this.id,
    this.name,
    this.me = false,
    this.size = 32,
    this.ring,
  });

  final String? id;
  final String? name;
  final bool me;
  final double size;

  /// A white ring, where faces overlap or sit on a colour.
  final Color? ring;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: personLook(context, id, me: me).fill,
        shape: BoxShape.circle,
        border: ring == null ? null : Border.all(color: ring!, width: 2),
      ),
      child: ExcludeSemantics(
        child: Text(
          me ? 'ME' : initialsOf(name),
          style: context.type.label.copyWith(
            color: colors.onItem,
            fontWeight: FontWeight.w800,
            fontSize: size * 0.34,
          ),
        ),
      ),
    );
  }
}

/// The chip above an item's name that says who it is kept with: a face and
/// [text], or people waited for when [waiting].
class PeopleChip extends StatelessWidget {
  const PeopleChip({
    super.key,
    required this.text,
    required this.waiting,
    this.id,
    this.name,
  });

  final String text;
  final bool waiting;

  /// The person whose face it shows.
  final String? id;
  final String? name;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.fromLTRB(
          Space.x4,
          Space.x4,
          Space.x12,
          Space.x4,
        ),
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: BorderRadius.circular(Corner.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (waiting)
              LineIcon.ui(UiIcon.people, size: 20, color: colors.inkSecondary)
            else
              PersonAvatar(id: id, name: name, size: 22),
            const SizedBox(width: Space.x8),
            Flexible(
              child: Text(
                text,
                style: context.type.label.copyWith(color: colors.ink),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What went wrong with a social call, in plain words (UX 5, 7).
String socialMessage(Object error) => switch (error) {
  SocialError(failure: SocialFailure.offline) =>
    'No connection. Try again when you’re online.',
  SocialError(failure: SocialFailure.signedOut) => 'Sign in again to share.',
  SocialError(failure: SocialFailure.inviteClosed) =>
    'This invite has been used or has run out. Ask for a new one.',
  SocialError(failure: SocialFailure.notAvailable) =>
    'This isn’t available any more. Ask for a new invite.',
  SocialError(failure: SocialFailure.noServer) =>
    'Sharing isn’t available in this version of Tend.',
  SignInError(failure: SignInFailure.wrongCode) =>
    'That code didn’t work. Check it, or send a new one.',
  SignInError(failure: SignInFailure.offline) =>
    'No connection. Try again when you’re online.',
  SignInError(failure: SignInFailure.otherAccount) =>
    'This phone has someone else’s things on it. Save a backup, then '
        'erase this phone’s data to sign in as someone else.',
  SignInError(failure: SignInFailure.noServer) =>
    'Sharing isn’t available in this version of Tend.',
  SignInError(failure: SignInFailure.tooSoon, :final wait) =>
    'A code was sent less than a minute ago. Use that one, or ask for '
        'another in ${wait!.inSeconds} ${wait.inSeconds == 1 ? 'second' : 'seconds'}.',
  SignInError(failure: SignInFailure.refused) =>
    'Couldn’t send a code just now. Try again in a minute.',
  _ => 'That didn’t work. Try again later.',
};
