import 'package:bijlidrop/app/app.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('renders pairing code and regenerates a new 6-digit code',
      (tester) async {
    await tester.pumpWidget(const BijliDropApp());

    final codeFinder = find.byKey(const Key('pairing_code_text'));
    expect(codeFinder, findsOneWidget);
    final initialCode = tester.widget<SelectableText>(codeFinder).data!;
    expect(RegExp(r'^\d{3} \d{3}$').hasMatch(initialCode), isTrue);

    await tester.tap(find.byKey(const Key('theme_toggle_button')));
    await tester.pump();

    await tester.tap(find.byKey(const Key('regenerate_code_button')));
    await tester.pump();
    final updatedCode = tester.widget<SelectableText>(codeFinder).data!;
    expect(RegExp(r'^\d{3} \d{3}$').hasMatch(updatedCode), isTrue);
  });
}
