/// How names sort everywhere (Today, Everything, People): ignoring case,
/// so "apple" comes before "Zebra", then by exact text so the order is
/// always the same (QS40).
int compareNames(String a, String b) {
  final c = a.toLowerCase().compareTo(b.toLowerCase());
  return c != 0 ? c : a.compareTo(b);
}
