import 'package:flutter_test/flutter_test.dart';
import 'package:ma/app.dart';

void main() {
  testWidgets('shows initial workspace screen', (tester) async {
    await tester.pumpWidget(const MaApp());
    expect(find.text('フォルダを開く'), findsWidgets);
    expect(find.text('MA'), findsOneWidget);
  });
}
