import 'package:flutter_test/flutter_test.dart';
import 'package:ma/app.dart';
import 'package:ma/widgets/empty_state.dart';

void main() {
  testWidgets('shows initial workspace screen', (tester) async {
    await tester.pumpWidget(const MaApp());
    expect(find.text('フォルダを開く'), findsWidgets);
    expect(find.text('MA'), findsOneWidget);
    // The content card must take real space (regression: a Stack with only
    // positioned children collapsed it to zero size).
    final size = tester.getSize(find.byType(EmptyState));
    expect(size.width, greaterThan(100));
    expect(size.height, greaterThan(100));
  });
}
