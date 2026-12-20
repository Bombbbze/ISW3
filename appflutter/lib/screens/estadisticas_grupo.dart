import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../little_cow_theme.dart';
import '../services/deudas_service.dart';

class EstadisticasGrupo extends StatefulWidget {
  const EstadisticasGrupo({super.key, required this.grupo, required this.api});
  final int grupo;
  final DeudasService api;
  @override
  State<EstadisticasGrupo> createState() => _EstadisticasGrupoState();
}

class _EstadisticasGrupoState extends State<EstadisticasGrupo> {
  late DateTime hasta;
  late DateTime desde;
  late Future<Fila> carga;
  String mes(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';
  Future<Fila> consultar() =>
      widget.api.estadisticas(widget.grupo, mes(desde), mes(hasta));
  @override
  void initState() {
    super.initState();
    final hoy = DateTime.now();
    hasta = DateTime(hoy.year, hoy.month);
    desde = DateTime(hoy.year, hoy.month - 5);
    carga = consultar();
  }

  @override
  void didUpdateWidget(EstadisticasGrupo anterior) {
    super.didUpdateWidget(anterior);
    if (anterior.grupo != widget.grupo) carga = consultar();
  }

  Future<void> periodo() async {
    final elegido = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
      initialDateRange: DateTimeRange(start: desde, end: hasta),
      helpText: 'Selecciona los meses inicial y final',
    );
    if (elegido == null || !mounted) return;
    setState(() {
      desde = DateTime(elegido.start.year, elegido.start.month);
      hasta = DateTime(elegido.end.year, elegido.end.month);
      carga = consultar();
    });
  }

  @override
  Widget build(BuildContext context) => FormPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Estadísticas del grupo',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        TextButton.icon(
          onPressed: periodo,
          icon: const Icon(Icons.date_range),
          label: Text('${mes(desde)} a ${mes(hasta)} · Cambiar período'),
        ),
        FutureBuilder<Fila>(
          future: carga,
          builder: (context, s) {
            if (s.connectionState != ConnectionState.done)
              return const LinearProgressIndicator();
            if (s.hasError)
              return Column(
                children: [
                  Text(
                    s.error is FormatException
                        ? (s.error as FormatException).message
                        : 'No se pudo cargar el informe.',
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      carga = consultar();
                    }),
                    child: const Text('Reintentar informe'),
                  ),
                ],
              );
            final r = s.data!;
            final meses = List<Fila>.from(r['meses']);
            final maximo = meses.fold<double>(
              0,
              (v, m) => math.max(
                v,
                math.max(double.parse(m['gastos']), double.parse(m['pagos'])),
              ),
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text("Gastos del período: \$${r['gastos']}"),
                Text("Pagos confirmados: \$${r['pagos']}"),
                if (r['sin_pagador'] != '0.00')
                  Text("Adelantos sin atribuir: \$${r['sin_pagador']}"),
                if (r['sin_asignar'] != '0.00')
                  Text("Gastos sin reparto registrado: \$${r['sin_asignar']}"),
                const Divider(),
                Text(
                  'Por integrante',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if ((r['usuarios'] as List).isEmpty)
                  const Text('Sin gastos atribuidos en este período.'),
                for (final u in r['usuarios'])
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(u['usuario']),
                    subtitle: Text(
                      "Adelantó \$${u['adelantado']} · Le correspondió \$${u['asignado']}",
                    ),
                  ),
                const Divider(),
                Text(
                  'Deudas al cierre',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final e in (r['deudas'] as Map).entries)
                  Text(
                    "${const {'pendiente': 'Pendientes', 'parcialmente_pagada': 'Parcialmente pagadas', 'saldada': 'Saldadas'}[e.key]}: ${e.value['cantidad']} · Saldo \$${e.value['saldo']}",
                  ),
                const Divider(),
                Text(
                  'Evolución mensual',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final m in meses)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(m['mes']),
                        for (final serie in ['gastos', 'pagos']) ...[
                          Text(
                            "${serie == 'gastos' ? 'Gastos' : 'Pagos confirmados'}: \$${m[serie]}",
                          ),
                          LinearProgressIndicator(
                            value: maximo == 0
                                ? 0
                                : double.parse(m[serie]) / maximo,
                            color: serie == 'gastos'
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(context).colorScheme.tertiary,
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );
}
