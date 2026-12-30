/// How an item looks (AP1 to AP3): a colour key and an icon key.
///
/// Keys, not drawn values: the app maps each key to a colour or an icon in
/// one place (tech spec TX67), so a redesign changes every item's look
/// without touching data.
library;

/// The palette keys, in the order the picker shows them (AP1, UX spec 8).
/// They are stored on items, so a redesign changes what a key is called
/// ([colourName]), never the key.
const itemColours = [
  'rose',
  'blue',
  'amber',
  'violet',
  'green',
  'teal',
  'coral',
  'prussian',
  'absinthe',
  'rosewood',
];

/// What the colour of [key] is called, for screen readers.
String colourName(String key) => switch (drawnColour(key)) {
  'rose' => 'Tyrian purple',
  'blue' => 'Lapis blue',
  'amber' => 'Cognac',
  'violet' => 'Heliotrope',
  'green' => 'Malachite green',
  'coral' => 'Oxblood',
  'prussian' => 'Prussian blue',
  'absinthe' => 'Absinthe green',
  'rosewood' => 'Rosewood',
  _ => 'Verdigris',
};

/// Drawn for a colour key the app does not know (AP3).
const fallbackColour = 'teal';

/// Drawn for an icon key the app does not know, and used when nothing
/// suggests a better one (AP2, AP3).
const fallbackIcon = 'dot';

bool isKnownColour(String key) => itemColours.contains(key);

/// The key to draw: [key] if known, else the fallback (AP3). The stored key
/// is never rewritten.
String drawnColour(String key) => isKnownColour(key) ? key : fallbackColour;

/// The colour for a new item with no preset (AP2): the palette key used
/// least among [inUse] (the colours of the person's active items), the
/// earliest in palette order on a tie.
String leastUsedColour(Iterable<String> inUse) {
  final counts = {for (final c in itemColours) c: 0};
  for (final c in inUse) {
    if (counts.containsKey(c)) counts[c] = counts[c]! + 1;
  }
  var best = itemColours.first;
  for (final c in itemColours) {
    if (counts[c]! < counts[best]!) best = c;
  }
  return best;
}

/// A colour for an item saved before items had one: the same key every
/// time for the same id, spread across the first seven keys. Only those: a
/// longer list would move old items to another colour.
String colourForOldItem(String id) {
  var h = 0;
  for (final unit in id.codeUnits) {
    h = (h * 31 + unit) & 0x7fffffff;
  }
  return itemColours[h % 7];
}
