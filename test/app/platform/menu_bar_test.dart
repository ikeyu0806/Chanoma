import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ma/features/focus/focus_timer.dart';
import 'package:ma/app/platform/menu_bar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const full = Duration(minutes: 25);

  test('menuBarTitle', () {
    expect(menuBarTitle(FocusPhase.focus, false, full, full), 'ma');
    expect(
      menuBarTitle(
        FocusPhase.focus,
        true,
        const Duration(minutes: 12, seconds: 5),
        full,
      ),
      'focus 12:05',
    );
    expect(
      menuBarTitle(
        FocusPhase.rest,
        true,
        const Duration(minutes: 4),
        const Duration(minutes: 5),
      ),
      'break 04:00',
    );
    expect(
      menuBarTitle(
        FocusPhase.focus,
        false,
        const Duration(minutes: 3, seconds: 9),
        full,
      ),
      '⏸ 03:09',
    );
  });

  test('bridge sends setTitle once for identical titles', () async {
    const channel = MethodChannel('test/menubar');
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    final bridge = MenuBarBridge(channel: channel);
    await bridge.setTitle('ma');
    await bridge.setTitle('ma');
    await bridge.setTitle('focus 24:59');
    expect(calls.map((c) => c.arguments), ['ma', 'focus 24:59']);
  });

  test('incoming toggleTimer triggers handler', () async {
    const channel = MethodChannel('test/menubar2');
    final bridge = MenuBarBridge(channel: channel);
    var toggled = 0;
    bridge.setToggleHandler(() => toggled++);
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
          'test/menubar2',
          const StandardMethodCodec().encodeMethodCall(
            const MethodCall('toggleTimer'),
          ),
          (_) {},
        );
    expect(toggled, 1);
  });
}
