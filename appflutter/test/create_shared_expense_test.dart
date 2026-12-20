import 'package:appflutter/screens/create_shared_expense_screen.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:appflutter/main.dart';

void main() {
  testWidgets('Rechaza montos no finitos y porcentajes fuera de rango', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => const CrearGastoScreen(
          grupoId: 1,
          integrantes: [
            {'username': 'Ana'},
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final campos = find.byType(EditableText);
    await tester.enterText(campos.first, 'NaN');
    await tester.tap(find.text('Crear'));
    await tester.pump();
    expect(find.text('Monto inválido'), findsOneWidget);
    await tester.enterText(campos.first, '12,50');
    await tester.tap(find.text('Equitativo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Personalizado').last);
    await tester.pumpAndSettle();
    await tester.enterText(campos.last, '101');
    await tester.ensureVisible(find.text('Crear'));
    await tester.tap(find.text('Crear'));
    await tester.pump();
    expect(
      find.text('Cada porcentaje debe estar entre 0 y 100'),
      findsOneWidget,
    );
  });
}
