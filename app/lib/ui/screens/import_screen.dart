import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../words/words.dart';
import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';

/// Bring in a backup (UX spec 3.8, ImportScreen.dc.html; XP3): from a file,
/// or pasted text. It adds what is new and changes nothing that is here, so
/// it is safe to repeat. A damaged, newer or non-Tend file is refused
/// calmly and nothing changes.
///
/// Pops with true when the person taps See Today.
class ImportScreen extends StatefulWidget {
  const ImportScreen({super.key});

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  final _text = TextEditingController();
  bool _busy = false;

  /// After bringing one in: what was added, and the backup's date if known.
  ImportReport? _report;
  LocalDate? _backupDate;

  /// After a refusal: why, in plain words.
  String? _refusal;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _chooseFile() async {
    final files = TendScope.filesOf(context);
    final String? text;
    try {
      text = await files.pickText();
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _refusal = 'That file could not be read. Is it a Tend backup?',
      );
      return;
    }
    if (text == null || !mounted) return;
    await _bringIn(text);
  }

  /// The day the backup was saved, from its own record, if it has one.
  LocalDate? _dateOf(String text) {
    try {
      final json = jsonDecode(text);
      final at = json is Map ? json['exportedAt'] : null;
      if (at is! String) return null;
      final t = DateTime.parse(at).toLocal();
      return LocalDate(t.year, t.month, t.day);
    } catch (_) {
      return null;
    }
  }

  Future<void> _bringIn(String text) async {
    final c = TendScope.read(context);
    setState(() => _busy = true);
    try {
      final r = await c.importText(text);
      if (!mounted) return;
      setState(() {
        _report = r;
        _backupDate = _dateOf(text);
        _refusal = null;
      });
    } on FormatException catch (e) {
      if (!mounted) return;
      setState(() => _refusal = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _reset() => setState(() {
    _report = null;
    _refusal = null;
    _text.clear();
  });

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).pop(),
          icon: const LineIcon.ui(UiIcon.back, size: 24, strokeWidth: 2.2),
        ),
        centerTitle: true,
        title: Text('Bring in a backup', style: t.headline),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          Space.margin,
          Space.x8,
          Space.margin,
          Space.x40,
        ),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: _refusal != null
            ? _refused(context)
            : _report != null
            ? _done(context, _report!)
            : _start(context),
      ),
    );
  }

  List<Widget> _start(BuildContext context) {
    final t = context.type;
    final colors = context.colors;
    return [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.x4),
        child: Text(
          'Adds what is new and skips what is already here. Nothing you '
          'have now is removed or changed.',
          style: t.body.copyWith(color: colors.inkSecondary, height: 1.5),
        ),
      ),
      const SizedBox(height: Space.x16),
      Pressable(
        key: const ValueKey('import-file'),
        onTap: _busy ? null : _chooseFile,
        pressedScale: 0.98,
        semanticLabel: 'Choose a backup file',
        child: ExcludeSemantics(
          child: CustomPaint(
            painter: _DashedBorder(colors.dashed, Corner.lg),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: Space.x16,
                vertical: Space.x24,
              ),
              decoration: BoxDecoration(
                color: colors.card,
                borderRadius: Corner.radius(Corner.lg),
              ),
              child: Column(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: colors.accentTint,
                      borderRadius: Corner.radius(Corner.md),
                    ),
                    alignment: Alignment.center,
                    child: CustomPaint(
                      size: const Size.square(26),
                      painter: _FileGlyph(colors.accentText),
                    ),
                  ),
                  const SizedBox(height: Space.x8),
                  Text('Choose a backup file', style: t.title3),
                  const SizedBox(height: Space.x2),
                  Text('tend-backup-….json', style: t.subhead),
                ],
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: Space.x16),
      Row(
        children: [
          Expanded(child: Container(height: 1, color: colors.hairline)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.x12),
            child: Text(
              'or paste it',
              style: t.subhead.weight(FontWeight.w700),
            ),
          ),
          Expanded(child: Container(height: 1, color: colors.hairline)),
        ],
      ),
      const SizedBox(height: Space.x16),
      TextField(
        key: const ValueKey('import-field'),
        controller: _text,
        minLines: 5,
        maxLines: 10,
        style: t.chip.weight(FontWeight.w600),
        decoration: InputDecoration(
          hintText: 'Paste the text from “Copy backup as text”',
          fillColor: colors.card,
        ),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: Space.x12),
      TendButton(
        key: const ValueKey('import-go'),
        label: 'Bring it in',
        tone: TendButtonTone.ink,
        onPressed: _busy || _text.text.trim().isEmpty
            ? null
            : () => _bringIn(_text.text),
      ),
    ];
  }

  List<Widget> _done(BuildContext context, ImportReport r) {
    final t = context.type;
    final colors = context.colors;
    final items = r.added['items'] ?? 0;
    final entries = r.added['entries'] ?? 0;
    final pauses = r.added['pauses'] ?? 0;
    final rows = [
      ('New things', items),
      ('Times done', entries),
      if (pauses > 0) ('Pauses', pauses),
    ];
    final notes = [
      if (r.pausesEnded > 0)
        'Ended ${r.pausesEnded} ${r.pausesEnded == 1 ? 'pause' : 'pauses'} '
            'sooner.',
      if (r.totalSkipped > 0) 'The rest was already here.',
    ];
    final date = _backupDate;
    return [
      _Verdict(
        ok: true,
        title: r.changedAnything ? 'Backup brought in' : 'Nothing new',
        line: !r.changedAnything
            ? 'Everything in this backup is already here.'
            : date == null
            ? null
            : 'From ${plainDate(date)} ${date.year}',
      ),
      if (r.changedAnything) ...[
        const SizedBox(height: Space.x16),
        TendCard(
          key: const ValueKey('import-result'),
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (label, n) in rows)
                Semantics(
                  label: '$label: $n',
                  excludeSemantics: true,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Space.x16,
                      vertical: Space.x16,
                    ),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: colors.rowLine)),
                    ),
                    child: Row(
                      children: [
                        Expanded(child: Text(label, style: t.callout)),
                        Text('$n', style: t.callout.weight(FontWeight.w800)),
                      ],
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(Space.x16),
                child: Text(
                  notes.isEmpty ? 'All of it was new.' : notes.join(' '),
                  style: t.subhead,
                ),
              ),
            ],
          ),
        ),
      ],
      const SizedBox(height: Space.x16),
      TendButton(
        key: const ValueKey('see-today'),
        label: 'See Today',
        tone: TendButtonTone.ink,
        onPressed: () => Navigator.of(context).pop(true),
      ),
    ];
  }

  List<Widget> _refused(BuildContext context) => [
    _Verdict(
      ok: false,
      title: 'That backup can’t be read',
      line:
          '$_refusal Nothing was brought in. Your data is exactly as it '
          'was.',
      lineKey: const ValueKey('import-result'),
    ),
    const SizedBox(height: Space.x16),
    TendButton(
      key: const ValueKey('import-retry'),
      label: 'Try another',
      tone: TendButtonTone.ink,
      onPressed: _reset,
    ),
  ];
}

/// The result card: a green tick or an amber mark, a title and one line.
class _Verdict extends StatelessWidget {
  const _Verdict({
    required this.ok,
    required this.title,
    this.line,
    this.lineKey,
  });
  final bool ok;
  final String title;
  final String? line;
  final Key? lineKey;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final colors = context.colors;
    return Semantics(
      liveRegion: true,
      child: TendCard(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.x16,
          vertical: Space.x24,
        ),
        child: Column(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ok
                    ? ItemPalette.of('green')
                    : context.colors.warningTint,
              ),
              alignment: Alignment.center,
              child: ok
                  ? LineIcon.ui(
                      UiIcon.tick,
                      size: 28,
                      color: colors.card,
                      strokeWidth: 3,
                    )
                  : Text('!', style: t.title2.copyWith(color: colors.warning)),
            ),
            const SizedBox(height: Space.x12),
            Semantics(
              header: true,
              child: Text(title, style: t.title2, textAlign: TextAlign.center),
            ),
            if (line != null) ...[
              const SizedBox(height: Space.x8),
              Text(
                line!,
                key: lineKey,
                style: t.body.copyWith(color: colors.inkSecondary, height: 1.5),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DashedBorder extends CustomPainter {
  _DashedBorder(this.color, this.radius);
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    ).deflate(1);
    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 10) {
        canvas.drawPath(metric.extractPath(d, d + 6), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) =>
      old.color != color || old.radius != radius;
}

/// A page with a folded corner and a down arrow (ImportScreen.dc.html).
class _FileGlyph extends CustomPainter {
  _FileGlyph(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..drawPath(
        Path()
          ..moveTo(6, 3)
          ..lineTo(14, 3)
          ..lineTo(18, 7)
          ..lineTo(18, 21)
          ..lineTo(6, 21)
          ..close(),
        p,
      )
      ..drawPath(
        Path()
          ..moveTo(14, 3)
          ..lineTo(14, 7)
          ..lineTo(18, 7),
        p,
      )
      ..drawLine(const Offset(12, 11), const Offset(12, 17), p)
      ..drawPath(
        Path()
          ..moveTo(9, 14)
          ..lineTo(12, 17)
          ..lineTo(15, 14),
        p,
      );
  }

  @override
  bool shouldRepaint(_FileGlyph old) => old.color != color;
}
