class FileNode {
  final String path;
  final String name;
  final bool isDirectory;

  const FileNode({
    required this.path,
    required this.name,
    required this.isDirectory,
  });
}

class TreeRow {
  final FileNode node;
  final int depth;

  const TreeRow(this.node, this.depth);
}
