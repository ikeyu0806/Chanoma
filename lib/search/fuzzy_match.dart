/// Case-insensitive subsequence score of [query] against a repo-relative
/// [path], or null when [query] is not a subsequence. Higher is better.
int? fuzzyScore(String query, String path) {
  if (query.isEmpty) return 0;
  final q = query.toLowerCase();
  final s = path.toLowerCase();
  final basenameStart = s.lastIndexOf('/') + 1;
  // Best alignment of the query over the path (dynamic programming), so a
  // later, better-placed match beats an earlier accidental one.
  const none = -1 << 30;
  var prev = List<int>.filled(s.length, none);
  for (var i = 0; i < q.length; i++) {
    final cur = List<int>.filled(s.length, none);
    var bestBefore = none; // max prev[k] for k < j - 1
    for (var j = 0; j < s.length; j++) {
      if (j >= 2 && prev[j - 2] > bestBefore) bestBefore = prev[j - 2];
      if (s[j] != q[i]) continue;
      var base = 10;
      if (j == 0 || '/_-.'.contains(s[j - 1])) base += 20;
      if (j >= basenameStart) base += 25;
      int? before;
      if (i == 0) {
        before = 0;
      } else {
        var best = bestBefore;
        if (j >= 1 && prev[j - 1] != none && prev[j - 1] + 15 > best) {
          best = prev[j - 1] + 15;
        }
        if (best != none) before = best;
      }
      if (before != null) cur[j] = before + base;
    }
    prev = cur;
  }
  final score = prev.reduce((a, b) => a > b ? a : b);
  if (score == none) return null;
  return score - path.length ~/ 10;
}

List<String> rankPaths(
  String query,
  Iterable<String> paths, {
  int limit = 50,
}) {
  final scored = <(String, int)>[];
  for (final path in paths) {
    final score = fuzzyScore(query, path);
    if (score != null) scored.add((path, score));
  }
  scored.sort((a, b) {
    final byScore = b.$2.compareTo(a.$2);
    if (byScore != 0) return byScore;
    final byLength = a.$1.length.compareTo(b.$1.length);
    if (byLength != 0) return byLength;
    return a.$1.compareTo(b.$1);
  });
  return [for (final e in scored.take(limit)) e.$1];
}
