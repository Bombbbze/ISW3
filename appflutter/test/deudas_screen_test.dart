import 'dart:async';
import 'package:appflutter/screens/deudas_screen.dart';
import 'package:appflutter/services/deudas_service.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class ApiPrueba extends DeudasService {
  int intentos = 0;
  bool fallo = true;
  final envio = Completer<void>();
  @override
  Future<Fila> detalle(int id) async {
    if (fallo) {
      fallo = false;
      throw const FormatException('Sin conexión');
    }
    return {
      'id': 1,
      'gasto': 1,
      'deudor': 'Bruno',
      'acreedor': 'Ana',
      'nombre_grupo': 'Casa',
      'fecha_gasto': '2026-12-01',
      'saldo': '10000.00',
      'disponible': intentos == 0 ? '10000.00' : '6000.00',
      'monto_original': '10000.00',
      'estado': 'pendiente',
    };
  }

  @override
  Future<List<Fila>> pagos(int id) async => [
    if (intentos > 0)
      {
        'id': 1,
        'estado': 'pendiente',
        'monto': '4000.00',
        'observaciones': '',
        'motivo_rechazo': '',
        'eventos': [],
      },
  ];
  @override
  Future<void> registrar(
    int id,
    String monto,
    String nota,
    XFile? archivo,
  ) async {
    intentos++;
    await envio.future;
  }
}

void main() {
  testWidgets('Reintenta, envía un pago una vez y actualiza el disponible', (
    t,
  ) async {
    final api = ApiPrueba();
    await t.pumpWidget(
      MaterialApp(
        home: DetalleDeuda(id: 1, usuario: 'Bruno', api: api),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Reintentar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Registrar pago'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, '4000,00');
    await t.tap(find.text('Enviar pago'));
    await t.pump(const Duration(milliseconds: 400));
    await t.pump();
    expect(api.intentos, 1);
    expect(
      t
          .widget<ElevatedButton>(
            find.widgetWithText(ElevatedButton, 'Registrar pago'),
          )
          .onPressed,
      isNull,
    );
    api.envio.complete();
    await t.pumpAndSettle();
    expect(find.textContaining('6000.00'), findsOneWidget);
    expect(find.text('Confirmar'), findsNothing);
  });
  testWidgets('Solo el acreedor ve la confirmación y el rechazo', (t) async {
    final api = ApiPrueba()
      ..fallo = false
      ..intentos = 1;
    await t.pumpWidget(
      MaterialApp(
        home: DetalleDeuda(id: 1, usuario: 'Ana', api: api),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Registrar pago'), findsNothing);
    expect(find.text('Confirmar'), findsOneWidget);
    await t.tap(find.text('Rechazar'));
    await t.pumpAndSettle();
    expect(
      t
          .widget<ElevatedButton>(
            find.widgetWithText(ElevatedButton, 'Rechazar'),
          )
          .onPressed,
      isNull,
    );
  });
}
