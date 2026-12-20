import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'file_index.dart';
import 'file_node.dart';
import 'file_tree_loader.dart';

class WorkspaceController extends ChangeNotifier {
  String? _rootPath;
  String? _selectedPath;
  String? _fileContent;
  String? _fileError;
  bool _isLoadingFile = false;
  int _requestId = 0;

  final Map<String, List<FileNode>> _children = {};
  final Set<String> _expanded = {};
  List<String>? _allFiles;

  String? get rootPath => _rootPath;
  String? get selectedPath => _selectedPath;
  String? get fileContent => _fileContent;
  String? get fileError => _fileError;
  bool get isLoadingFile => _isLoadingFile;

  Future<void> openFolder(String path) async {
    _requestId++;
    _rootPath = path;
    _allFiles = null;
    _children.clear();
    _expanded.clear();
    _selectedPath = null;
    _fileContent = null;
    _fileError = null;
    _isLoadingFile = false;
    final children = await listDirectory(path);
    if (_rootPath != path) return;
    _children[path] = children;
    notifyListeners();
  }

  /// Leaves the folder: nothing is open afterwards.
  void close() {
    _requestId++;
    _rootPath = null;
    _allFiles = null;
    _children.clear();
    _expanded.clear();
    _selectedPath = null;
    _fileContent = null;
    _fileError = null;
    _isLoadingFile = false;
    notifyListeners();
  }

  /// Every file under the root (repo-relative), loaded lazily and cached.
  Future<List<String>> allFiles() async {
    final cached = _allFiles;
    if (cached != null) return cached;
    final root = _rootPath;
    if (root == null) return const [];
    final files = await listAllFiles(root);
    if (_rootPath != root) return files;
    return _allFiles ??= files;
  }

  /// Expands every ancestor directory of [absolutePath] and selects it.
  Future<void> revealFile(String absolutePath) async {
    await expandTo(absolutePath);
    await selectFile(absolutePath);
  }

  /// Expands every ancestor directory of [absolutePath] (no selection).
  Future<void> expandTo(String absolutePath) async {
    final root = _rootPath;
    if (root == null) return;
    final dirs = <String>[];
    var dir = p.dirname(absolutePath);
    while (dir != root && p.isWithin(root, dir)) {
      dirs.add(dir);
      dir = p.dirname(dir);
    }
    for (final d in dirs.reversed) {
      if (_rootPath != root) return;
      if (!_expanded.contains(d)) await toggleDirectory(d);
    }
  }

  bool isExpanded(String dirPath) => _expanded.contains(dirPath);

  Future<void> toggleDirectory(String dirPath) async {
    if (_expanded.contains(dirPath)) {
      _expanded.remove(dirPath);
      notifyListeners();
      return;
    }
    if (!_children.containsKey(dirPath)) {
      final root = _rootPath;
      final children = await listDirectory(dirPath);
      if (_rootPath != root) return;
      _children[dirPath] = children;
    }
    _expanded.add(dirPath);
    notifyListeners();
  }

  List<TreeRow> visibleRows() {
    final root = _rootPath;
    if (root == null) return const [];
    final rows = <TreeRow>[];
    void walk(String dir, int depth) {
      for (final node in _children[dir] ?? const <FileNode>[]) {
        rows.add(TreeRow(node, depth));
        if (node.isDirectory &&
            _expanded.contains(node.path) &&
            _children.containsKey(node.path)) {
          walk(node.path, depth + 1);
        }
      }
    }

    walk(root, 0);
    return rows;
  }

  Future<void> selectFile(String path) async {
    final id = ++_requestId;
    _selectedPath = path;
    _isLoadingFile = true;
    _fileContent = null;
    _fileError = null;
    notifyListeners();

    final (content, error) = await _readFile(path);
    if (id != _requestId) return;
    _fileContent = content;
    _fileError = error;
    _isLoadingFile = false;
    notifyListeners();
  }

  Future<void> reloadSelectedFile() async {
    final path = _selectedPath;
    if (path == null) return;
    final id = ++_requestId;
    var (content, error) = await _readFile(path);
    if (id != _requestId) return;
    if (!File(path).existsSync()) {
      content = null;
      error = 'File was deleted';
    }
    if (content == _fileContent && error == _fileError) return;
    _fileContent = content;
    _fileError = error;
    _isLoadingFile = false;
    notifyListeners();
  }

  Future<void> refreshTree() async {
    final root = _rootPath;
    if (root == null) return;
    _allFiles = null;
    final dirs = _children.keys.toList();
    final results = <String, List<FileNode>>{};
    for (final dir in dirs) {
      results[dir] = await listDirectory(dir);
    }
    if (_rootPath != root) return;
    for (final entry in results.entries) {
      if (entry.value.isEmpty && !Directory(entry.key).existsSync()) {
        _children.remove(entry.key);
        _expanded.remove(entry.key);
      } else {
        _children[entry.key] = entry.value;
      }
    }
    notifyListeners();
  }

  Future<(String?, String?)> _readFile(String path) => readTextFile(path);

  String? relativePath(String path) {
    final root = _rootPath;
    if (root == null) return null;
    return p.relative(path, from: root);
  }
}

/// Reads a text file for display: (content, error message).
Future<(String?, String?)> readTextFile(String path) async {
  String? content;
  String? error;
  try {
    final file = File(path);
    final length = await file.length();
    if (length > 2 * 1024 * 1024) {
      error = 'File is too large (over 2 MB)';
    } else {
      final bytes = await file.readAsBytes();
      final head = bytes.length < 8000 ? bytes.length : 8000;
      var binary = false;
      for (var i = 0; i < head; i++) {
        if (bytes[i] == 0) {
          binary = true;
          break;
        }
      }
      if (binary) {
        error = 'Binary files can\'t be shown';
      } else {
        content = utf8.decode(bytes, allowMalformed: true);
      }
    }
  } on FileSystemException {
    error = 'Couldn\'t read the file';
  }
  return (content, error);
}
