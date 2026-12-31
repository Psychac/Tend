import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../words/words.dart';
import '../feedback.dart';
import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';

/// Opens the note of [day], a day the person did [item] (E12). However the
/// sheet is closed, what was typed is kept, and Undo puts the old note back:
/// a tap beside the sheet never loses a note.
Future<void> editNote(BuildContext context, Item item, LocalDate day) async {
  final c = TendScope.read(context);
  final entry = noteEntryOn(c.reads.viewFor(item), day, c.userId);
  if (entry == null) return;
  final messenger = ScaffoldMessenger.of(context);
  final was = entry.note ?? '';
  var now = was;
  await showTendSheet<void>(
    context,
    builder: (_) => _NoteSheet(
      title: item.name,
      day: capitalise(formatDate(day, c.today)),
      text: was,
      onlyYou: item.mode != ItemMode.justMe,
      onChanged: (text) => now = text,
    ),
  );
  if (now.trim() == was) return;
  final saved = await c.setNote(item, day, now);
  if (!saved) {
    messenger.say('Couldn’t save the note.');
    return;
  }
  messenger.sayUndo(
    c.settings,
    now.trim().isEmpty ? 'Note removed' : 'Note saved',
    () => c.setNote(item, day, was),
  );
}

class _NoteSheet extends StatefulWidget {
  const _NoteSheet({
    required this.title,
    required this.day,
    required this.text,
    required this.onlyYou,
    required this.onChanged,
  });
  final String title;
  final String day;
  final String text;

  /// Whether to say that nobody else sees it: on an item kept with someone.
  final bool onlyYou;
  final ValueChanged<String> onChanged;

  @override
  State<_NoteSheet> createState() => _NoteSheetState();
}

class _NoteSheetState extends State<_NoteSheet> {
  late final _text = TextEditingController(text: widget.text);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader(title: widget.title, subtitle: widget.day),
        const SizedBox(height: Space.x16),
        TextField(
          key: const ValueKey('note-text'),
          controller: _text,
          autofocus: true,
          minLines: 3,
          maxLines: 8,
          style: t.body,
          textCapitalization: TextCapitalization.sentences,
          inputFormatters: [LengthLimitingTextInputFormatter(maxNoteLength)],
          decoration: const InputDecoration(hintText: 'Write a note'),
          onChanged: widget.onChanged,
        ),
        if (widget.onlyYou) ...[
          const SizedBox(height: Space.x8),
          Text('Only you see your notes.', style: t.subhead),
        ],
        const SizedBox(height: Space.x16),
        TendButton(
          key: const ValueKey('note-save'),
          label: 'Save',
          tone: TendButtonTone.ink,
          onPressed: () => Navigator.pop(context),
        ),
      ],
    );
  }
}

/// The person's notes on an item, on its page: "Add a note" once it is done
/// today, then the notes, latest first. A tap opens one to change it.
class NotesCard extends StatefulWidget {
  const NotesCard({super.key, required this.view, required this.canWrite});
  final ItemView view;

  /// Off for an archived item, whose history is only read (L1).
  final bool canWrite;

  /// How many it shows before "Show all".
  static const rows = 3;

  @override
  State<NotesCard> createState() => _NotesCardState();
}

class _NotesCardState extends State<NotesCard> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final t = context.type;
    final colors = context.colors;
    final view = widget.view;
    final today = view.today;
    final notes = notesOf(view, c.userId);
    final todays = noteEntryOn(view, today, c.userId);
    final canAdd = widget.canWrite && todays != null && todays.note == null;
    if (notes.isEmpty && !canAdd) return const SizedBox.shrink();
    final shown = _all ? notes : notes.take(NotesCard.rows).toList();
    final more = notes.length > shown.length;
    const padding = EdgeInsets.symmetric(
      horizontal: Space.x16,
      vertical: Space.x12,
    );
    return Padding(
      padding: const EdgeInsets.only(top: Space.x16),
      child: TendCard(
        key: const ValueKey('notes'),
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.x16,
                Space.x16,
                Space.x16,
                Space.x8,
              ),
              child: Text('Notes', style: t.headline),
            ),
            if (canAdd)
              CardRow(
                key: const ValueKey('note-add'),
                last: notes.isEmpty,
                padding: padding,
                onTap: () => editNote(context, view.item, today),
                child: Text(
                  'Add a note for today',
                  style: t.callout.copyWith(color: colors.accentText),
                ),
              ),
            for (final (i, e) in shown.indexed)
              CardRow(
                key: ValueKey('note-${e.occurredOn.toIso()}'),
                last: i == shown.length - 1 && !more,
                padding: padding,
                onTap: widget.canWrite
                    ? () => editNote(context, view.item, e.occurredOn)
                    : null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      capitalise(formatDate(e.occurredOn, today)),
                      style: t.subhead,
                    ),
                    const SizedBox(height: Space.x2),
                    Text(e.note!, style: t.callout),
                  ],
                ),
              ),
            if (more)
              CardRow(
                key: const ValueKey('notes-all'),
                last: true,
                padding: padding,
                onTap: () => setState(() => _all = true),
                child: Text(
                  'Show all ${notes.length}',
                  style: t.callout.copyWith(color: colors.accentText),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
