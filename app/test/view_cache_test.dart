import 'package:flutter_test/flutter_test.dart';
import 'package:tend/state/view_cache.dart';
import 'package:tend_domain/tend_domain.dart';

import 'support/fixtures.dart';

void main() {
  test('QS97 an equal context after a reload is adopted', () async {
    final c = await make();
    final item = await c.addFromPreset(preset('walk'));
    final cache = ViewCache();
    final pause = Pause(
      id: 'p1',
      itemId: item.id,
      from: c.today,
      createdAt: c.now,
      createdBy: c.userId,
    );
    ItemView get(List<Pause> pauses) => cache.get(
      c.items.single,
      const [],
      today: c.today,
      settingRows: const [],
      settings: c.settings,
      pauses: pauses,
      overrides: const [],
    );

    final first = get([pause]);
    // A reload: new lists, the same rows. The view is kept.
    final reloaded = [pause];
    final before = ViewCache.rowComparisons;
    expect(identical(get(reloaded), first), isTrue);
    expect(ViewCache.rowComparisons, before + 1);
    // Every later look with those lists is an identity check.
    for (var i = 0; i < 5; i++) {
      get(reloaded);
    }
    expect(ViewCache.rowComparisons, before + 1);
  });
}
