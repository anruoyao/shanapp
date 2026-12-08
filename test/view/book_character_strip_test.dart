import 'package:book/entity/book_character.dart';
import 'package:book/view/book/book_character_strip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('character cards scroll and open the complete profile', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const description = '游历四海。\n曾在青崖修行。\n后来回到故乡。';
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: BookCharacterStrip(
            characters: [
              BookCharacter(name: '林遥', role: '主角'),
              BookCharacter(name: '沈枝'),
              BookCharacter(name: '叶归', role: '同门', description: description),
            ],
          ),
        ),
      ),
    );

    expect(find.text('角色卡'), findsOneWidget);
    expect(find.text('主角'), findsOneWidget);
    expect(find.byIcon(Icons.person), findsNWidgets(3));
    expect(find.text('叶归').hitTestable(), findsNothing);
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(-240, 0),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('叶归').hitTestable());
    await tester.pumpAndSettle();

    final sheet = find.byType(BottomSheet);
    expect(
      find.descendant(of: sheet, matching: find.text('叶归')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.text('同门')),
      findsOneWidget,
    );
    final bio = tester.widget<Text>(
      find.descendant(of: sheet, matching: find.text(description)),
    );
    expect(bio.maxLines, isNull);
  });

  testWidgets('books without characters hide the section', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: BookCharacterStrip(characters: [])),
    );
    expect(find.text('角色卡'), findsNothing);
  });
}
