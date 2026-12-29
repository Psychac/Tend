import 'package:tend_domain/tend_domain.dart';

import 'text.dart';

// The words for small wins (domain spec DV4). They never say "you": on a
// shared item someone else may have done part of it.

/// A win on its own line: "First full week".
String winName(SmallWinKind kind) => switch (kind) {
  SmallWinKind.firstFullWeek => 'First full week',
  SmallWinKind.tenth => 'Done 10 times',
  SmallWinKind.bestStreak => 'Best streak beaten',
  SmallWinKind.week => 'A week',
  SmallWinKind.month => 'A month',
  SmallWinKind.hundredDays => '100 days',
  SmallWinKind.longest => 'The longest so far',
};

/// What the message after Done adds. [unit] is what the item's streak counts
/// in, or null when its steps are not even.
String winSentence(SmallWin win, EveryUnit? unit) => switch (win.kind) {
  SmallWinKind.firstFullWeek => 'That’s the first full week',
  SmallWinKind.tenth => 'That’s 10 times now',
  SmallWinKind.bestStreak =>
    'Best streak yet: ${win.count} '
        '${unit == null ? 'in a row' : everyUnitWord(unit, win.count)}',
  // Days without come by themselves, never from an entry.
  SmallWinKind.week ||
  SmallWinKind.month ||
  SmallWinKind.hundredDays ||
  SmallWinKind.longest => winName(win.kind),
};

/// [message] followed by [sentence], with one full stop between them.
String andThen(String message, String sentence) =>
    '$message${message.endsWith('.') ? '' : '.'} $sentence';
