import 'package:appflutter/screens/estadisticas_grupo.dart';
import 'package:appflutter/services/deudas_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class InformePrueba extends DeudasService {
  final grupos = <int>[];
  @override
  Future<Fila> estadisticas(int grupo, String desde, String hasta) async {
    grupos.add(grupo);
    return {
      'gastos': '30000.00',
      'pagos': '10000.00',
      'sin_pagador': '0.00',
      'sin_asignar': '0.00',
      'usuarios': [],
      'deudas': {},
      'meses': [
        {'mes': '2025-11', 'gastos': '30000.00', 'pagos': '10000.00'},
      ],
    };
  }
}

void main() {
  testWidgets(
    'Muestra ambas series y consulta nuevamente al cambiar de grupo',
    (t) async {
      final api = InformePrueba();
      Future<void> abrir(int grupo) async {
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: EstadisticasGrupo(grupo: grupo, api: api),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
      }

      await abrir(1);
      expect(find.text(r'Gastos del período: $30000.00'), findsOneWidget);
      expect(find.text(r'Pagos confirmados: $10000.00'), findsNWidgets(2));
      expect(find.byType(LinearProgressIndicator), findsNWidgets(2));
      await abrir(2);
      expect(api.grupos, [1, 2]);
    },
  );
}
