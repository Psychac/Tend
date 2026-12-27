import 'package:flutter_test/flutter_test.dart';
import 'package:tend/social/lately_text.dart';
import 'package:tend_domain/tend_domain.dart';

/// The words of a Lately line, and what a push shows after its round (TX45).
void main() {
  LatelyLine line(
    String person, {
    String? name,
    String? cheered,
    String? cheeredName,
    int minute = 0,
    String item = 'Gym',
  }) => LatelyLine(
    personId: person,
    personName: name,
    itemId: 'i1',
    itemName: item,
    on: LocalDate(2026, 12, 23),
    recordedAt: DateTime.utc(2026, 12, 23, 9, minute),
    cheeredId: cheered,
    cheeredName: cheeredName,
  );

  test('a session, a cheer received, a cheer sent', () {
    expect(latelyText(line('u2', name: 'Sam'), 'u1'), 'Sam did Gym');
    expect(
      latelyText(line('u2', name: 'Sam', cheered: 'u1'), 'u1'),
      'Sam cheered you on Gym',
    );
    expect(
      latelyText(
        line('u1', name: 'Asha', cheered: 'u2', cheeredName: 'Sam'),
        'u1',
      ),
      'You cheered Sam on Gym',
    );
    expect(latelyText(line('u9'), 'u1'), 'Someone did Gym');
  });

  test('TX45 what arrived is what others did since, never one\'s own', () {
    final old = line('u2', name: 'Sam');
    final mine = line('u1', cheered: 'u2', minute: 1);
    final fresh = line('u2', name: 'Sam', cheered: 'u1', minute: 2);
    expect(arrivedFromOthers([old], [fresh, mine, old], 'u1'), [fresh]);
    expect(arrivedFromOthers([old, fresh], [fresh, old], 'u1'), isEmpty);
  });

  test('SY4 a renamed shared item is not news of what was done before', () {
    final before = line('u2', name: 'Sam', item: 'Bins');
    final after = line('u2', name: 'Sam', item: 'Bins and recycling');
    expect(arrivedFromOthers([before], [after], 'u1'), isEmpty);
  });
}
