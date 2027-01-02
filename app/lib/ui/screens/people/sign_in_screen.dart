import 'package:material_ui/material_ui.dart';

import '../../../social/account_controls.dart';
import '../../../social/app_social.dart';
import '../../../social/social_model.dart';
import '../../close_route.dart';
import '../../kit/kit.dart';
import '../../kit/primitives.dart';
import '../../kit/tokens.dart';
import 'people_kit.dart';

/// Signs in, if needed, and says whether the person is signed in after.
Future<bool> ensureSignedIn(BuildContext context) async {
  final social = SocialScope.read(context);
  if (social.signedIn) return true;
  final done = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => const SignInScreen(),
      fullscreenDialog: true,
    ),
  );
  return done ?? false;
}

/// Opens the code screen again when Android closed Tend while the person was
/// getting the code from their email. Called once at start, after the social
/// model has loaded.
Future<void> resumeSignIn(NavigatorState? navigator, SocialModel social) async {
  if (social.pendingSignIn?.reopen != true) return;
  await navigator?.push<bool>(
    MaterialPageRoute(
      builder: (_) => const SignInScreen(),
      fullscreenDialog: true,
    ),
  );
}

/// Sign in by email code (tech spec 9.9, UX 3.9 step 3): the name others
/// will see and an email, then the code from the email (6 to 10 digits, as
/// the project sets it; Supabase's default is now 8). Pops with
/// true once signed in. The person's things move to the account and stay
/// private (TX49).
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _code = TextEditingController();
  bool _codeSent = false;
  bool _busy = false;
  String? _error;

  /// Another account's data is on this phone (TX86): offer to erase it.
  bool _otherAccount = false;

  @override
  void initState() {
    super.initState();
    if (SocialScope.read(context).pendingSignIn case final waiting?) {
      _name.text = waiting.name;
      _email.text = waiting.email;
      _codeSent = true;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  bool get _emailOk =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_email.text.trim());
  bool get _canSend => !_busy && _name.text.trim().isNotEmpty && _emailOk;
  bool get _canVerify =>
      !_busy && RegExp(r'^\d{6,10}$').hasMatch(_code.text.trim());

  Future<void> _run(Future<void> Function() f) async {
    setState(() {
      _busy = true;
      _error = null;
      _otherAccount = false;
    });
    try {
      await f();
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _error = socialMessage(e);
          _otherAccount =
              e is SignInError && e.failure == SignInFailure.otherAccount;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() => _run(() async {
    try {
      await SocialScope.read(context)
          .sendCode(_email.text, displayName: _name.text);
    } on SignInError catch (e) {
      // One is on its way already, so there is a code to type in.
      if (mounted && e.failure == SignInFailure.tooSoon) {
        setState(() => _codeSent = true);
      }
      rethrow;
    }
    if (mounted) setState(() => _codeSent = true);
  });

  Future<void> _otherEmail() async {
    await SocialScope.read(context).forgetSignIn();
    if (!mounted) return;
    setState(() {
      _codeSent = false;
      _code.clear();
      _error = null;
      _otherAccount = false;
    });
  }

  /// Erases this phone's data after asking, so the person can sign in
  /// (TX86, QS83). Unsent changes and everything here are lost.
  Future<void> _erase() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Erase this phone’s data?'),
        content: const Text(
          'Everything on this phone goes, including anything not yet '
          'shared. Save a backup from You first if you want to keep it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: const ValueKey('erase-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Erase'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    await _run(() async {
      await SocialScope.read(context).eraseThisPhone();
      if (mounted) setState(() => _codeSent = false);
    });
  }

  Future<void> _verify() => _run(() async {
    final close = closerOf(context);
    await SocialScope.read(context)
        .signIn(_email.text, _code.text, displayName: _name.text);
    close(true);
  });

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final colors = context.colors;
    final social = SocialScope.read(context);
    return PopScope<Object?>(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) social.closeSignIn();
      },
      child: Scaffold(
        appBar: PageBar(
          close: true,
          onBack: () => Navigator.of(context).pop(false),
        ),
        body: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  Space.margin,
                  Space.x12,
                  Space.margin,
                  Space.x24,
                ),
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      _codeSent
                          ? 'What’s the code?'
                          : 'Where should we send your code?',
                      style: t.title1,
                    ),
                  ),
                  const SizedBox(height: Space.x12),
                  Text(
                    _codeSent
                        ? 'We sent a code to ${_email.text.trim()}. It works '
                              'for a few minutes.'
                        : 'Sharing needs an account, so your phones can keep up '
                              'with each other. Everything you don’t share stays '
                              'private.',
                    style: t.body.copyWith(color: colors.inkSecondary),
                  ),
                  const SizedBox(height: Space.x20),
                  if (!_codeSent) ...[
                    TendField(
                      key: const ValueKey('sign-in-name'),
                      controller: _name,
                      hint: 'Your name',
                      label: 'Your name, as others will see it',
                      autofocus: true,
                      autofillHints: const [AutofillHints.givenName],
                      textCapitalization: TextCapitalization.words,
                      maxLength: 40,
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: Space.x12),
                    TendField(
                      key: const ValueKey('sign-in-email'),
                      controller: _email,
                      hint: 'Email',
                      label: 'Email',
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => _canSend ? _send() : null,
                    ),
                    const SizedBox(height: Space.x12),
                    Text('There is no password to remember.', style: t.subhead),
                  ] else
                    TendField(
                      key: const ValueKey('sign-in-code'),
                      controller: _code,
                      hint: 'Code',
                      label: 'The code from the email',
                      keyboardType: TextInputType.number,
                      autofocus: true,
                      autofillHints: const [AutofillHints.oneTimeCode],
                      maxLength: 10,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => _canVerify ? _verify() : null,
                    ),
                  if (_error != null) ...[
                    const SizedBox(height: Space.x12),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _error!,
                        key: const ValueKey('sign-in-error'),
                        style: t.callout.copyWith(color: colors.warning),
                      ),
                    ),
                    if (_otherAccount) ...[
                      const SizedBox(height: Space.x8),
                      TendButton(
                        key: const ValueKey('erase-phone'),
                        label: 'Erase this phone’s data',
                        tone: TendButtonTone.quiet,
                        onPressed: _busy ? null : _erase,
                      ),
                    ],
                  ],
                ],
              ),
            ),
            PageActions(
              children: [
                if (!_codeSent)
                  TendButton(
                    key: const ValueKey('send-code'),
                    label: _busy ? 'Sending…' : 'Send the code',
                    line: UiIcon.mail,
                    onPressed: _canSend ? _send : null,
                  )
                else ...[
                  TendButton(
                    key: const ValueKey('new-code'),
                    label: 'Send a new code',
                    tone: TendButtonTone.quiet,
                    onPressed: _busy ? null : _send,
                  ),
                  TendButton(
                    key: const ValueKey('other-email'),
                    label: 'Use a different email',
                    tone: TendButtonTone.quiet,
                    onPressed: _busy ? null : _otherEmail,
                  ),
                  TendButton(
                    key: const ValueKey('verify-code'),
                    label: _busy ? 'Signing in…' : 'Sign in',
                    line: UiIcon.tick,
                    onPressed: _canVerify ? _verify : null,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
