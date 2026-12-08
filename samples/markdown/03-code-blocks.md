# コードブロック

言語ごとのハイライトと、言語指定なし・長い行・記号の表示を確認します。

## TypeScript

```ts
type Review = { path: string; reviewed: boolean };

export const pending = (items: Review[]): string[] =>
  items.filter((r) => !r.reviewed).map((r) => r.path);
```

## Python

```python
from dataclasses import dataclass

@dataclass
class Comment:
    line: int
    body: str

    def summary(self) -> str:
        return f"L{self.line}: {self.body[:40]}"
```

## Go

```go
func Pending(items []Review) []string {
	var out []string
	for _, r := range items {
		if !r.Reviewed {
			out = append(out, r.Path)
		}
	}
	return out
}
```

## Dart

```dart
Future<void> refresh() async {
  if (_isRefreshing) return;
  final files = await _git.changedFiles(root);
  _files = [for (final f in files) if (!f.isGenerated) f];
  notifyListeners();
}
```

## Shell と JSON と YAML

```bash
#!/usr/bin/env bash
set -euo pipefail
ma "$HOME/workspace/self-made-editor"   # フォルダを開く
```

```json
{ "lastFolder": "/path/to/repo", "sideBySide": false, "themeMode": "auto" }
```

```yaml
fonts:
  - family: JetBrainsMonoNL
    fonts:
      - asset: assets/fonts/JetBrainsMonoNL-Regular.ttf
```

## diff

```diff
-  notifyListeners();
+  notifyListeners(); // updated by AI
```

## 言語指定なし

```
plain text block
記号: != == => >= <= -> :: ... // /* */
```

## 長い行

```ts
const veryLongLine = someFunctionWithAVeryLongName(firstArgument, secondArgument, thirdArgument, fourthArgument, fifthArgument);
```

## インデントによるコードブロック

    four-space indented code
    second line
