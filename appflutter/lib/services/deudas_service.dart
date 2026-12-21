import 'dart:async';
import 'dart:convert';
import 'package:file_selector/file_selector.dart';
import 'package:http/http.dart' as http;
import 'api_service.dart';

typedef Fila = Map<String, dynamic>;

int? centavos(String entrada) {
  final valor = entrada.trim().replaceAll(',', '.');
  if (!RegExp(r'^\d{1,8}(\.\d{1,2})?$').hasMatch(valor)) return null;
  final partes = valor.split('.');
  return int.parse(partes.first) * 100 +
      (partes.length == 1 ? 0 : int.parse(partes.last.padRight(2, '0')));
}

String importe(int puntos) =>
    '${puntos ~/ 100}.${(puntos % 100).toString().padLeft(2, '0')}';

class DeudasService {
  const DeudasService();
  Future<dynamic> _solicitar(String ruta, {Fila? datos, XFile? archivo}) async {
    final token = ApiService.token;
    if (token == null) throw const FormatException('Vuelve a iniciar sesión.');
    final uri = Uri.parse('${ApiService.baseUrl}/$ruta');
    final cliente = http.Client();
    try {
      final http.BaseRequest peticion;
      if (archivo != null) {
        if (await archivo.length() > 1048576)
          throw const FormatException('El comprobante admite hasta 1 MiB.');
        peticion = http.MultipartRequest('POST', uri)
          ..fields.addAll(datos!.cast<String, String>())
          ..files.add(
            http.MultipartFile.fromBytes(
              'comprobante',
              await archivo.readAsBytes(),
              filename: archivo.name,
            ),
          );
      } else {
        final req = http.Request(datos == null ? 'GET' : 'POST', uri);
        if (datos != null) {
          req.headers['Content-Type'] = 'application/json';
          req.body = jsonEncode(datos);
        }
        peticion = req;
      }
      peticion.headers['Authorization'] = 'Token $token';
      final res = await cliente
          .send(peticion)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 20));
      if (res.statusCode >= 400) {
        final cuerpo = jsonDecode(utf8.decode(res.bodyBytes));
        throw FormatException(
          cuerpo is Map
              ? cuerpo.values.join(' ')
              : 'Error HTTP ${res.statusCode}',
        );
      }
      return jsonDecode(utf8.decode(res.bodyBytes));
    } on http.ClientException {
      throw const FormatException('No se pudo conectar con LittleCow.');
    } on TimeoutException {
      throw const FormatException(
        'Tiempo agotado. Actualiza el historial antes de volver a enviar.',
      );
    } finally {
      cliente.close();
    }
  }

  Future<List<Fila>> deudas() async =>
      List<Fila>.from(await _solicitar('deudas/'));
  Future<Fila> estadisticas(int grupo, String desde, String hasta) async =>
      await _solicitar('grupos/$grupo/estadisticas/?desde=$desde&hasta=$hasta');
  Future<Fila> detalle(int id) async => await _solicitar('deudas/$id/');
  Future<List<Fila>> pagos(int id) async =>
      List<Fila>.from(await _solicitar('deudas/$id/pagos/'));
  Future<void> registrar(
    int id,
    String monto,
    String nota,
    XFile? archivo,
  ) async {
    await _solicitar(
      'deudas/$id/pagos/',
      datos: {'monto': monto, 'observaciones': nota},
      archivo: archivo,
    );
  }

  Future<void> resolver(int id, bool confirmar, String motivo) async {
    await _solicitar(
      'pagos/$id/${confirmar ? 'confirmar' : 'rechazar'}/',
      datos: confirmar ? {} : {'motivo_rechazo': motivo},
    );
  }
}
