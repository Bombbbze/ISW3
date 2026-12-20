# Desarrollo local

Desde esta carpeta, instalar dependencias y arrancar el backend:

```powershell
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\start-local.ps1
```

El script prepara la base SQLite local y sirve la API en http://127.0.0.1:8000/api/.
Esta base comienza vacía: registra una cuenta desde la aplicación. La configuración
original PostgreSQL permanece en `LittlecowApi/settings.py`; la configuración
SQLite se activa únicamente con `--settings=LittlecowApi.settings_local`.

En otra terminal, desde `appflutter`:

```powershell
flutter run -d chrome --web-port 5173
```

Prueba del flujo del backend (usa una base temporal):

```powershell
.\.venv\Scripts\python.exe manage.py test lc_api --settings=LittlecowApi.settings_local
```
