import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xiaowo/app/widgets/global_side_menu.dart';

void main() {
  setUp(() => GlobalSideMenuController.close());

  testWidgets('opens the sidebar on a normal left swipe from the page body',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: GlobalSideMenuHost(
          child: Scaffold(
            body: Center(child: Text('Xiaowo page content')),
          ),
        ),
      ),
    );

    final gesture = await tester.startGesture(const Offset(250, 400));
    await gesture.moveBy(const Offset(-90, 4));
    await tester.pump();

    expect(GlobalSideMenuController.isOpen.value, isTrue);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('聊天与关系'), findsOneWidget);

    await gesture.up();
    await tester.pump();
  });
}
