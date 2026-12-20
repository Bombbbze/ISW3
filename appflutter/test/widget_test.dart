import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:appflutter/main.dart';
import 'package:appflutter/services/api_service.dart';

void main() {
  testWidgets('Nueva sesion muestra el formulario de acceso', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await ApiService.init();
    await tester.pumpWidget(const MyApp());
    expect(find.text('Nombre de usuario'), findsOneWidget);
    expect(find.textContaining('Reg'), findsOneWidget);
  });
}
