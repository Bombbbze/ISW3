import 'package:appflutter/services/auth_service.dart';
import 'package:flutter/material.dart';
import 'deudas_screen.dart';
import '../little_cow_theme.dart';
import '../services/user_service.dart';
import 'create_group_screen.dart';
import 'login_screen.dart';
import 'group_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Map<String, dynamic>? _usuario;
  List<Map<String, dynamic>> _grupos = [];
  bool _cargando = true;

  Future<void> _cargarDatos() async {
    final perfil = await UserService.getPerfilUsuario();
    final grupos = await UserService.getMisGrupos();
    if (!mounted) return;

    setState(() {
      _usuario = perfil;
      _grupos = grupos;
      _cargando = false;
    });
  }

  Future<void> _cargarGrupos() async {
    _grupos = await UserService.getMisGrupos();
    if (!mounted) return;
    setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _cargarDatos();
  }

  void _cerrarSesion() {
    AuthService.logout();
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando || _usuario == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text("LittleCow"),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: "Cerrar sesión",
            onPressed: _cerrarSesion,
          ),
        ],
      ),
      body: PageContent(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [ink, Color(0xFF2B7055)],
                ),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.account_balance_wallet_outlined,
                    color: Color(0xFFCEE6D6),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    "Hola, ${_usuario!['username']}",
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _grupos.length == 1
                        ? "1 grupo activo"
                        : "${_grupos.length} grupos activos",
                    style: const TextStyle(color: Color(0xFFCEE6D6)),
                  ),
                ],
              ),
            ),
            ElevatedButton.icon(
              icon: const Icon(Icons.account_balance_wallet_outlined),
              label: const Text('Mis deudas'),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => DeudasScreen(
                    usuario: _usuario!['username'],
                    grupos: _grupos,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 28),
            Text(
              "Tus grupos",
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              icon: const Icon(Icons.add),
              label: const Text("Crear grupo"),
              onPressed: () async {
                final creado = await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CreateGroupScreen()),
                );
                if (creado == true) {
                  await _cargarDatos(); // Recargar si se creó uno nuevo
                }
              },
            ),
            const SizedBox(height: 20),
            if (_grupos.isEmpty)
              const FormPanel(
                child: ListTile(
                  leading: Icon(Icons.group_outlined),
                  title: Text("Aún no tienes grupos"),
                  subtitle: Text(
                    "Crea un grupo para empezar a compartir gastos.",
                  ),
                ),
              ),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _grupos.length,
              itemBuilder: (context, index) {
                final grupo = _grupos[index];
                return Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 10,
                    ),
                    leading: const CircleAvatar(
                      child: Icon(Icons.group_outlined),
                    ),
                    title: Text(grupo['nombre']),
                    subtitle: Text(
                      "Ingreso: \$${grupo['ingreso_personal']} | Porcentaje: ${double.parse(grupo['porcentaje'].toString()).toStringAsFixed(2)}%",
                    ),
                    trailing: grupo['es_jefe']
                        ? const Icon(
                            Icons.star_rounded,
                            color: Color(0xFF926018),
                            semanticLabel: "Administrador",
                          )
                        : const Icon(Icons.chevron_right),
                    onTap: () async {
                      final bool? actualizado = await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => GrupoDetalleScreen(grupo: grupo),
                        ),
                      );
                      if (actualizado == true) {
                        await _cargarGrupos();
                      }
                    },
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
