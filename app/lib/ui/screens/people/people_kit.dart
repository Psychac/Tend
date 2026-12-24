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
Color personColour(String? id, {bool me = false}) {
  if (me) return ItemPalette.of('coral');
  const others = ['blue', 'teal', 'violet', 'green', 'rose', 'amber'];
  final h = (id ?? '').codeUnits.fold<int>(
    7,
    (a, c) => (a * 31 + c) & 0x7fffffff,
  );
  return ItemPalette.of(others[h % others.length]);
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
        color: personColour(id, me: me),
        shape: BoxShape.circle,
        border: ring == null ? null : Border.all(color: ring!, width: 2),
      ),
      child: ExcludeSemantics(
        child: Text(
          me ? 'ME' : initialsOf(name),
          style: context.type.label.copyWith(
            color: colors.card,
            fontWeight: FontWeight.w800,
            fontSize: size * 0.34,
          ),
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
  SignInError(failure: SignInFailure.refused) =>
    'Couldn’t send a code just now. Try again in a minute.',
  _ => 'That didn’t work. Try again later.',
};

/// A short message at the bottom of the screen.
void showMessage(BuildContext context, String text) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.clearSnackBars();
  messenger.showSnackBar(SnackBar(content: Text(text)));
}

/// A text field on the paper, in the add screen's style.
class TendField extends StatelessWidget {
  const TendField({
    super.key,
    required this.controller,
    required this.hint,
    this.label,
    this.keyboardType,
    this.autofocus = false,
    this.autofillHints,
    this.textCapitalization = TextCapitalization.none,
    this.onChanged,
    this.onSubmitted,
    this.maxLength,
  });

  final TextEditingController controller;
  final String hint;

  /// Read by screen readers.
  final String? label;
  final TextInputType? keyboardType;
  final bool autofocus;
  final Iterable<String>? autofillHints;
  final TextCapitalization textCapitalization;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final int? maxLength;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    OutlineInputBorder border(Color c) => OutlineInputBorder(
      borderRadius: Corner.radius(Corner.md),
      borderSide: BorderSide(color: c, width: 2),
    );
    return TextField(
      controller: controller,
      autofocus: autofocus,
      keyboardType: keyboardType,
      autofillHints: autofillHints,
      textCapitalization: textCapitalization,
      maxLength: maxLength,
      style: context.type.title3,
      decoration: InputDecoration(
        hintText: hint,
        labelText: label,
        floatingLabelBehavior: FloatingLabelBehavior.never,
        counterText: '',
        filled: true,
        fillColor: colors.card,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: Space.x16,
          vertical: Space.x16,
        ),
        enabledBorder: border(colors.card),
        focusedBorder: border(colors.ink),
      ),
      onChanged: onChanged,
      onSubmitted: onSubmitted,
    );
  }
}
