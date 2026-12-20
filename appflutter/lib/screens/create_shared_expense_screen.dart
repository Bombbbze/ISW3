import 'package:flutter/material.dart';
import '../little_cow_theme.dart';
import '../services/gastos_service.dart';

class CrearGastoScreen extends StatefulWidget {
  final int grupoId;

  final List<Map<String, dynamic>> integrantes; // Agregado

  const CrearGastoScreen({
    super.key,
    required this.grupoId,
    required this.integrantes,
  });

  @override
  State<CrearGastoScreen> createState() => _CrearGastoScreenState();
}

class _CrearGastoScreenState extends State<CrearGastoScreen> {
  final _montoController = TextEditingController();
  String _metodo = 'EQUITATIVO';
  String? _mensaje;

  final Map<String, double> _porcentajes = {};

  @override
  void initState() {
    super.initState();
    // Inicializar porcentajes en 0
    for (var i in widget.integrantes) {
      _porcentajes[i['username']] = 0;
    }
  }

  void _crearGasto() async {
    final monto = double.tryParse(_montoController.text.replaceAll(',', '.'));
    if (monto == null || !monto.isFinite || monto <= 0) {
      setState(() => _mensaje = "Monto inválido");
      return;
    }

    if (_metodo == 'PERSONALIZADO') {
      if (_porcentajes.values.any((p) => !p.isFinite || p < 0 || p > 100)) {
        setState(() => _mensaje = 'Cada porcentaje debe estar entre 0 y 100');
        return;
      }
      final suma = _porcentajes.values.fold(0.0, (a, b) => a + b);
      if ((suma - 100).abs() > 0.01) {
        setState(() => _mensaje = "La suma de porcentajes debe ser 100");
        return;
      }
    }

    final exito = await GastosService.crearGastoPersonalizado(
      monto: monto,
      metodo: _metodo,
      grupoId: widget.grupoId,
      porcentajes: _metodo == 'PERSONALIZADO' ? _porcentajes : null,
    );

    if (!mounted) return;
    if (exito) {
      Navigator.pop(context, true);
    } else {
      setState(() => _mensaje = "Error al crear gasto");
    }
  }

  @override
  void dispose() {
    _montoController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Crear Gasto")),
      body: PageContent(
        maxWidth: 540,
        child: FormPanel(
          child: Column(
            spacing: 12,
            children: [
              TextField(
                controller: _montoController,
                decoration: const InputDecoration(labelText: "Monto"),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _metodo,
                items: const [
                  DropdownMenuItem(
                    value: 'EQUITATIVO',
                    child: Text('Equitativo'),
                  ),
                  DropdownMenuItem(
                    value: 'PROPORCIONAL',
                    child: Text('Proporcional'),
                  ),
                  DropdownMenuItem(
                    value: 'PERSONALIZADO',
                    child: Text('Personalizado'),
                  ),
                ],
                onChanged: (value) => setState(() => _metodo = value!),
                decoration: const InputDecoration(
                  labelText: "Método de distribución",
                ),
              ),

              const SizedBox(height: 20),
              if (_metodo == 'PERSONALIZADO') ...[
                const Text("Asignar porcentajes a integrantes:"),
                ...widget.integrantes.map((i) {
                  return TextFormField(
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: "${i['username']} (%)",
                    ),
                    onChanged: (val) {
                      final porcentaje =
                          double.tryParse(val.replaceAll(',', '.')) ??
                          (val.trim().isEmpty ? 0.0 : double.nan);
                      setState(() {
                        _porcentajes[i['username']] = porcentaje;
                      });
                    },
                  );
                }),
                const SizedBox(height: 10),
                Text(
                  "Total: ${_porcentajes.values.fold(0.0, (a, b) => a + b).toStringAsFixed(2)}%",
                  style: TextStyle(
                    color:
                        (_porcentajes.values.fold(0.0, (a, b) => a + b) - 100)
                                .abs() >
                            0.01
                        ? Colors.red
                        : Colors.green,
                  ),
                ),
              ],

              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: _crearGasto,
                child: const Text("Crear"),
              ),
              if (_mensaje != null)
                Padding(
                  padding: const EdgeInsets.only(top: 20),
                  child: Text(_mensaje!),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
