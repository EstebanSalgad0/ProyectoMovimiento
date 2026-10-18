import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medicina_app/core/widgets/movimiento.dart';

void main() {
  Future<void> montar(WidgetTester tester, Widget w) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: Column(children: [w])),
    ),
  );

  testWidgets('el número cuenta hasta su valor y conserva el formato', (tester) async {
    await montar(
      tester,
      const Column(
        children: [NumeroAnimado('92'), NumeroAnimado('2,0 s'), NumeroAnimado('1.240 reps'), NumeroAnimado('—')],
      ),
    );
    expect(find.text('—'), findsOneWidget);
    expect(find.text('0'), findsOneWidget); // empieza en cero
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.text('92'), findsNothing); // todavía contando
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('92'), findsOneWidget);
    expect(find.text('2,0 s'), findsOneWidget);
    expect(find.text('1.240 reps'), findsOneWidget);
  });

  testWidgets('escalonar aparece de forma gradual y termina visible', (tester) async {
    await montar(tester, Column(children: escalonar([const Text('a'), const Text('b')])));
    double opacidad(String t) =>
        tester.widget<Opacity>(find.ancestor(of: find.text(t), matching: find.byType(Opacity)).first).opacity;
    expect(opacidad('a'), lessThan(1));
    await tester.pump(const Duration(milliseconds: 800));
    expect(opacidad('a'), 1);
    expect(opacidad('b'), 1);
  });
}
