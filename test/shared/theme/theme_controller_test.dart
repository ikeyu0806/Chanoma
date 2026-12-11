import 'package:flutter_test/flutter_test.dart';
import 'package:ma/shared/theme/ma_colors.dart';
import 'package:ma/shared/theme/ma_palette.dart';
import 'package:ma/shared/theme/theme_controller.dart';

ThemeController _at(
  DateTime Function() now, [
  MaThemeMode m = MaThemeMode.auto,
]) => ThemeController(now: now, mode: m, autoTick: false);

void main() {
  tearDown(() => MaColors.activate(MaPalette.day));

  test('auto resolves by hour', () {
    DateTime t(int h, int m) => DateTime(2026, 1, 1, h, m);
    expect(_at(() => t(5, 59)).palette, same(MaPalette.night));
    expect(_at(() => t(6, 0)).palette, same(MaPalette.day));
    expect(_at(() => t(17, 59)).palette, same(MaPalette.day));
    expect(_at(() => t(18, 0)).palette, same(MaPalette.night));
  });

  test('setMode and cycleMode update palette and MaColors', () {
    final c = _at(() => DateTime(2026, 1, 1, 12));
    expect(c.palette, same(MaPalette.day));
    c.cycleMode();
    expect(c.mode, MaThemeMode.day);
    c.cycleMode();
    expect(c.mode, MaThemeMode.night);
    expect(MaColors.background, MaPalette.night.background);
    c.cycleMode();
    expect(c.mode, MaThemeMode.auto);
    expect(MaColors.background, MaPalette.day.background);
    c.setMode(MaThemeMode.night);
    expect(MaColors.palette, same(MaPalette.night));
  });

  test('labels', () {
    expect(themeModeLabel(MaThemeMode.auto), 'auto');
    expect(themeModeLabel(MaThemeMode.day), 'day');
    expect(themeModeLabel(MaThemeMode.night), 'night');
  });

  test('reevaluate notifies only when the palette changes', () {
    var hour = 12;
    final c = _at(() => DateTime(2026, 1, 1, hour));
    var n = 0;
    c.addListener(() => n++);
    c.reevaluate();
    expect(n, 0);
    hour = 19;
    c.reevaluate();
    expect(n, 1);
    expect(MaColors.palette, same(MaPalette.night));
    c.reevaluate();
    expect(n, 1);
    c.setMode(MaThemeMode.day);
    hour = 3;
    c.reevaluate();
    expect(c.palette, same(MaPalette.day));
  });
}
