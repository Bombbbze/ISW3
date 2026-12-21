import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';
import '../little_cow_theme.dart';
import '../services/deudas_service.dart';
import 'estadisticas_grupo.dart';

String estado(dynamic valor) => switch (valor) {
  'pendiente' => 'Pendiente',
  'parcialmente_pagada' => 'Parcialmente pagada',
  'saldada' => 'Saldada',
  'confirmado' => 'Confirmado',
  'rechazado' => 'Rechazado',
  'registrado' => 'Registrado',
  _ => valor.toString(),
};
String fecha(dynamic valor) {
  final d = DateTime.tryParse('$valor')?.toLocal();
  return d == null
      ? ''
      : '${d.day}/${d.month}/${d.year} ${d.hour}:${d.minute.toString().padLeft(2, '0')}';
}

String mensaje(Object? e) =>
    e is FormatException ? e.message : 'No se pudieron cargar los datos.';

class DeudasScreen extends StatefulWidget {
  const DeudasScreen({
    super.key,
    required this.usuario,
    required this.grupos,
    this.api = const DeudasService(),
  });
  final String usuario;
  final List<Fila> grupos;
  final DeudasService api;
  @override
  State<DeudasScreen> createState() => _DeudasState();
}

class _DeudasState extends State<DeudasScreen> {
  late Future<List<Fila>> carga;
  int grupo = 0;
  String vista = 'Por pagar';
  @override
  void initState() {
    super.initState();
    carga = widget.api.deudas();
  }

  void actualizar() => setState(() {
    carga = widget.api.deudas();
  });
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Mis deudas'),
      actions: [
        IconButton(
          onPressed: actualizar,
          icon: const Icon(Icons.refresh),
          tooltip: 'Actualizar',
        ),
      ],
    ),
    body: PageContent(
      child: Column(
        children: [
          DropdownButtonFormField<int>(
            initialValue: grupo,
            decoration: const InputDecoration(labelText: 'Grupo'),
            items: [
              const DropdownMenuItem(value: 0, child: Text('Todos los grupos')),
              for (final g in widget.grupos)
                DropdownMenuItem(
                  value: g['id'] as int,
                  child: Text(g['nombre']),
                ),
            ],
            onChanged: (v) => setState(() => grupo = v ?? 0),
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final v in ['Por pagar', 'Por cobrar', 'Estadísticas'])
                ChoiceChip(
                  label: Text(v),
                  selected: v == vista,
                  onSelected: (_) => setState(() => vista = v),
                ),
            ],
          ),
          if (vista == 'Estadísticas' && grupo != 0)
            EstadisticasGrupo(grupo: grupo, api: widget.api)
          else if (vista == 'Estadísticas')
            const Text(
              'Selecciona un grupo para ver sus estadísticas por período.',
            ),
          FutureBuilder<List<Fila>>(
            future: carga,
            builder: (context, s) {
              if (s.connectionState != ConnectionState.done)
                return const CircularProgressIndicator();
              if (s.hasError)
                return Column(
                  children: [
                    Text(mensaje(s.error)),
                    TextButton(
                      onPressed: actualizar,
                      child: const Text('Reintentar'),
                    ),
                  ],
                );
              final filas = s.data!.where(
                (f) => grupo == 0 || f['grupo'] == grupo,
              );
              if (vista == 'Estadísticas') {
                int suma(String rol) => filas
                    .where((f) => f[rol] == widget.usuario)
                    .fold(0, (total, f) => total + centavos(f['saldo'])!);
                return FormPanel(
                  child: Column(
                    children: [
                      const Text('Mi saldo actual'),
                      Text('Saldo por pagar: \$${importe(suma('deudor'))}'),

                      Text('Saldo por cobrar: \$${importe(suma('acreedor'))}'),
                      for (final e in [
                        'pendiente',
                        'parcialmente_pagada',
                        'saldada',
                      ])
                        Text(
                          '${estado(e)}: ${filas.where((f) => f['estado'] == e).length}',
                        ),
                    ],
                  ),
                );
              }
              final pagar = vista == 'Por pagar';
              final visibles = filas.where(
                (f) => f[pagar ? 'deudor' : 'acreedor'] == widget.usuario,
              );
              if (visibles.isEmpty)
                return Text(
                  'Sin deudas ${vista.toLowerCase()} en esta selección.',
                );
              return Column(
                children: [
                  for (final f in visibles)
                    Card(
                      child: ListTile(
                        title: Text(
                          '${f[pagar ? 'acreedor' : 'deudor']} · \$${f['saldo']}',
                        ),
                        subtitle: Text(
                          '${f['nombre_grupo']} · ${estado(f['estado'])}',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => DetalleDeuda(
                                id: f['id'],
                                usuario: widget.usuario,
                                api: widget.api,
                              ),
                            ),
                          );
                          if (mounted) actualizar();
                        },
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    ),
  );
}

class DetalleDeuda extends StatefulWidget {
  const DetalleDeuda({
    super.key,
    required this.id,
    required this.usuario,
    required this.api,
  });
  final int id;
  final String usuario;
  final DeudasService api;
  @override
  State<DetalleDeuda> createState() => _DetalleState();
}

class _DetalleState extends State<DetalleDeuda> {
  late Future<(Fila, List<Fila>)> carga;
  bool ocupado = false;
  Future<(Fila, List<Fila>)> cargar() async =>
      (await widget.api.detalle(widget.id), await widget.api.pagos(widget.id));
  @override
  void initState() {
    super.initState();
    carga = cargar();
  }

  void actualizar() => setState(() {
    carga = cargar();
  });
  Future<void> operar(Future<void> Function() accion) async {
    if (ocupado) return;
    setState(() => ocupado = true);
    try {
      await accion();
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Operación registrada')));
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(mensaje(e))));
    } finally {
      if (mounted)
        setState(() {
          ocupado = false;
          carga = cargar();
        });
    }
  }

  Future<void> registrar(Fila d) async {
    final datos = await showDialog<(String, String, XFile?)>(
      context: context,
      builder: (_) => FormularioPago(disponible: d['disponible']),
    );
    if (datos != null && mounted)
      await operar(
        () => widget.api.registrar(widget.id, datos.$1, datos.$2, datos.$3),
      );
  }

  Future<void> resolver(Fila p, bool confirmar) async {
    String motivo = '';
    final aceptar = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, cambiar) => AlertDialog(
          title: Text(
            confirmar
                ? '¿Confirmar pago de \$${p['monto']}?'
                : 'Rechazar pago de \$${p['monto']}',
          ),
          content: confirmar
              ? const Text('Confirma que recibiste este monto.')
              : TextField(
                  maxLength: 2000,
                  decoration: const InputDecoration(
                    labelText: 'Motivo del rechazo',
                  ),
                  onChanged: (v) => cambiar(() => motivo = v.trim()),
                ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: confirmar || motivo.isNotEmpty
                  ? () => Navigator.pop(ctx, true)
                  : null,
              child: Text(confirmar ? 'Confirmar' : 'Rechazar'),
            ),
          ],
        ),
      ),
    );
    if (aceptar == true && mounted)
      await operar(() => widget.api.resolver(p['id'], confirmar, motivo));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Detalle de deuda')),
    body: PageContent(
      child: FutureBuilder<(Fila, List<Fila>)>(
        future: carga,
        builder: (context, s) {
          if (s.connectionState != ConnectionState.done)
            return const Center(child: CircularProgressIndicator());
          if (s.hasError)
            return Column(
              children: [
                Text(mensaje(s.error)),
                TextButton(
                  onPressed: actualizar,
                  child: const Text('Reintentar'),
                ),
              ],
            );
          final (d, pagos) = s.data!;
          final deudor = d['deudor'] == widget.usuario;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FormPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("${d['nombre_grupo']} · Gasto #${d['gasto']}"),
                    Text(fecha(d['fecha_gasto'])),
                    Text("De ${d['deudor']} a ${d['acreedor']}"),
                    Text("Monto original: \$${d['monto_original']}"),
                    Text("Saldo: \$${d['saldo']}"),
                    Text("Disponible para registrar: \$${d['disponible']}"),
                    Text(estado(d['estado'])),
                    if (deudor && centavos(d['disponible'])! > 0)
                      ElevatedButton(
                        onPressed: ocupado ? null : () => registrar(d),
                        child: const Text('Registrar pago'),
                      ),
                  ],
                ),
              ),
              Text(
                'Historial de pagos',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (pagos.isEmpty)
                const Text('Todavía no hay pagos registrados.'),
              for (final p in pagos.reversed)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text("\$${p['monto']} · ${estado(p['estado'])}"),
                        if (p['observaciones'] != '') Text(p['observaciones']),
                        if (p['motivo_rechazo'] != '')
                          Text("Motivo: ${p['motivo_rechazo']}"),
                        for (final e in p['eventos'])
                          Text(
                            "${estado(e['tipo'])} · ${e['actor']} · ${fecha(e['fecha'])}",
                          ),
                        if (!deudor && p['estado'] == 'pendiente')
                          Wrap(
                            children: [
                              TextButton(
                                onPressed: ocupado
                                    ? null
                                    : () => resolver(p, true),
                                child: const Text('Confirmar'),
                              ),
                              TextButton(
                                onPressed: ocupado
                                    ? null
                                    : () => resolver(p, false),
                                child: const Text('Rechazar'),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              if (ocupado) const LinearProgressIndicator(),
            ],
          );
        },
      ),
    ),
  );
}

class FormularioPago extends StatefulWidget {
  const FormularioPago({super.key, required this.disponible});
  final String disponible;
  @override
  State<FormularioPago> createState() => _FormularioState();
}

class _FormularioState extends State<FormularioPago> {
  String monto = '', nota = '';
  XFile? archivo;
  String? error;
  Future<void> adjuntar() async {
    try {
      final elegido = await openFile();
      if (elegido == null) return;
      if (await elegido.length() > 1048576)
        throw const FormatException('El comprobante admite hasta 1 MiB.');
      if (mounted)
        setState(() {
          archivo = elegido;
          error = null;
        });
    } catch (e) {
      if (mounted)
        setState(
          () => error = e is FormatException
              ? e.message
              : 'No se pudo abrir el archivo.',
        );
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Registrar pago'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Disponible: \$${widget.disponible}'),
        TextField(
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Monto del pago'),
          onChanged: (v) => monto = v,
        ),
        TextField(
          maxLength: 2000,
          decoration: const InputDecoration(
            labelText: 'Observaciones (opcional)',
          ),
          onChanged: (v) => nota = v,
        ),
        TextButton.icon(
          onPressed: adjuntar,
          icon: const Icon(Icons.attach_file),
          label: Text(archivo?.name ?? 'Adjuntar comprobante'),
        ),
        if (error != null) Text(error!),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      ElevatedButton(
        onPressed: () {
          final puntos = centavos(monto);
          if (puntos == null ||
              puntos <= 0 ||
              puntos > centavos(widget.disponible)!) {
            setState(
              () => error =
                  'Ingresa un monto positivo dentro del disponible, con hasta dos decimales.',
            );
            return;
          }
          Navigator.pop(context, (importe(puntos), nota.trim(), archivo));
        },
        child: const Text('Enviar pago'),
      ),
    ],
  );
}
