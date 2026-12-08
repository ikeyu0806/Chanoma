import 'package:flutter/foundation.dart';

class CommentTemplates extends ChangeNotifier {
  CommentTemplates({List<String> items = const []}) : items = List.of(items);

  List<String> items;

  void replace(List<String> next) {
    items = List.of(next);
    notifyListeners();
  }
}
