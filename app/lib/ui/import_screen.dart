import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'scope.dart';
import 'tokens.dart';
import 'widgets.dart';

/// Import a Tend export from a file, or by pasting it (XP3). Safe to repeat: rows already here
/// are skipped. A file that is damaged, from a newer app or not a Tend export
/// is refused with a plain message and nothing changes.
class ImportScreen extends StatefulWidget {
  const ImportScreen({super.key});

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  final _text = TextEditingController();
  String? _message;
  bool _error = false;
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    if (data?.text != null) setState(() => _text.text = data!.text!);
  }

  Future<void> _chooseFile() async {
    final files = TendScope.filesOf(context);
    final String? text;
    try {
      text = await files.pickText();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = true;
        _message = 'That file could not be read. Is it a Tend export?';
      });
      return;
    }
    if (text == null || !mounted) return;
    await _import(text);
  }

  Future<void> _import(String text) async {
    final c = TendScope.of(context);
    setState(() => _busy = true);
    try {
      final r = await c.importText(text);
      final added = r.added['items'] ?? 0;
      final entries = r.added['entries'] ?? 0;
      final ended = r.pausesEnded == 0
          ? ''
          : ' Ended ${r.pausesEnded} '
                '${r.pausesEnded == 1 ? 'pause' : 'pauses'} sooner.';
      if (!mounted) return;
      setState(() {
        _error = false;
        _message = !r.changedAnything
            ? 'Nothing new: everything in this file is already here.'
            : r.totalAdded == 0
            ? 'Nothing new to add.$ended'
            : 'Added $added ${added == 1 ? 'thing' : 'things'} and '
                  '$entries ${entries == 1 ? 'time' : 'times'} done.'
                  '${r.totalSkipped == 0 ? '' : ' The rest was already here.'}'
                  '$ended';
      });
    } on FormatException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = true;
        _message = e.message;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final colors = context.colors;
    return Scaffold(
      appBar: AppBar(title: Text('Import', style: t.headline)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          Space.margin,
          Space.x16,
          Space.margin,
          Space.x48,
        ),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          Text(
            'Choose a file you exported from Tend. Anything already here '
            'is skipped, so it is safe to do twice.',
            style: t.subhead,
          ),
          const SizedBox(height: Space.x16),
          TendButton(
            key: const ValueKey('import-file'),
            label: 'Choose a file',
            onPressed: _busy ? null : _chooseFile,
          ),
          if (_message != null) ...[
            const SizedBox(height: Space.x16),
            Text(
              _message!,
              key: const ValueKey('import-result'),
              style: t.subhead.copyWith(
                color: _error ? colors.ink : colors.inkSecondary,
              ),
            ),
          ],
          const SizedBox(height: Space.x32),
          Text('Or paste an export', style: t.subhead),
          const SizedBox(height: Space.x8),
          TextField(
            key: const ValueKey('import-field'),
            controller: _text,
            minLines: 6,
            maxLines: 12,
            decoration: const InputDecoration(hintText: 'Paste here'),
            onChanged: (_) => setState(() => _message = null),
          ),
          const SizedBox(height: Space.x12),
          Row(
            children: [
              Expanded(
                child: TendButton(
                  key: const ValueKey('import-paste'),
                  label: 'Paste from clipboard',
                  tone: TendButtonTone.quiet,
                  onPressed: _paste,
                ),
              ),
              const SizedBox(width: Space.x12),
              Expanded(
                child: TendButton(
                  key: const ValueKey('import-go'),
                  label: 'Import',
                  tone: TendButtonTone.quiet,
                  onPressed: _busy || _text.text.trim().isEmpty
                      ? null
                      : () => _import(_text.text),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
