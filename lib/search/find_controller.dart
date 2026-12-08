import 'package:flutter/foundation.dart';

class FindController extends ChangeNotifier {
  String query = '';
  int currentIndex = 0;
  int matchCount = 0;
  bool visible = false;

  /// Bumped on every [open] so the bar can re-focus its field.
  int openCount = 0;

  void open() {
    visible = true;
    openCount++;
    notifyListeners();
  }

  void close() {
    if (!visible && query.isEmpty) return;
    visible = false;
    query = '';
    currentIndex = 0;
    matchCount = 0;
    notifyListeners();
  }

  void setQuery(String value) {
    if (value == query) return;
    query = value;
    currentIndex = 0;
    notifyListeners();
  }

  void next() {
    if (matchCount == 0) return;
    currentIndex = (currentIndex + 1) % matchCount;
    notifyListeners();
  }

  void previous() {
    if (matchCount == 0) return;
    currentIndex = (currentIndex - 1 + matchCount) % matchCount;
    notifyListeners();
  }

  void setMatchCount(int count) {
    if (count == matchCount) return;
    matchCount = count;
    if (currentIndex >= count) currentIndex = count == 0 ? 0 : count - 1;
    notifyListeners();
  }
}
