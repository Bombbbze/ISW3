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


## Entorno Docker de desarrollo

Desde la raíz de esta copia, configura `.env` tomando `.env.example` como referencia. Usa dos valores aleatorios privados distintos. La copia local preparada ya incluye ese archivo excluido de Git.

```powershell
docker compose config --quiet
docker compose build
docker compose up -d --wait db
docker compose run --rm api python manage.py migrate --noinput
docker compose up -d --wait api
docker compose ps
docker compose logs --tail 50 api db
docker compose exec api python manage.py showmigrations lc_api
docker compose exec api python manage.py test lc_api
```

Django aplica las migraciones existentes de lc_api y las dependencias de autenticación, sesiones y administración. El servidor de desarrollo publica la API en http://127.0.0.1:8000/api/. Para Android, conecta el dispositivo o emulador con depuración USB, ejecuta `adb reverse tcp:8000 tcp:8000` y luego `flutter run` desde appflutter. Así la dirección local que ya usa Flutter llega al puerto del equipo.

Para detener los servicios, ejecuta `docker compose stop`. Para reanudarlos, usa `docker compose start`. PostgreSQL utiliza el volumen littlecow-etapa3_datos. Conserva el volumen y el archivo .env entre ejecuciones.


## Etapa 4 — Consulta de deudas

El jefe puede enviar el identificador de un integrante en el campo opcional `pagador` de POST `/api/crear-gasto/`. Con pagador explícito, Django conserva una cuota por participante y gasto. Las cuotas en cero y la participación del pagador no generan cobro. Los clientes anteriores pueden seguir omitiendo el pagador. El servidor no atribuye deudas a gastos sin ese dato.

Con autenticación por token, GET `/api/deudas/?posicion=acreedor&grupo=1` muestra las cuentas por cobrar propias de ese grupo. Usa `posicion=deudor` para cuentas por pagar. Ambos filtros son opcionales. GET `/api/deudas/<id>/` devuelve el detalle a cualquiera de las dos partes que pertenezca al grupo. Los importes tienen dos decimales. En esta etapa el saldo coincide con el monto original y el estado es pendiente.

La migración aditiva 0003 preserva los registros anteriores. Un nuevo reparto conserva los centavos asignando los restos mayores primero, con desempate por orden de membresía. Las altas posteriores de integrantes no cambian cuotas existentes. Las salidas con deudas y la eliminación de grupos con cuotas devuelven HTTP 409.

Desde la raíz de la copia, ejecuta `docker compose exec api python manage.py test lc_api` para comprobar el flujo legado y las pruebas de origen, acceso, conservación y redondeo de cuotas.


## Etapa 5 — Pagos

Todas las rutas requieren token. El deudor registra un pago total o parcial mediante POST /api/deudas/<id>/pagos/ con monto positivo, observaciones opcionales y, en multipart, un archivo comprobante opcional de hasta 1 MiB. El archivo se guarda en PostgreSQL para incluirlo en las transacciones y respaldos. GET sobre la misma ruta devuelve los pagos con sus eventos, actores y fechas. Las partes con acceso a la deuda pueden descargar el archivo con GET /api/pagos/<id>/comprobante/.

Solo el acreedor puede enviar POST /api/pagos/<id>/confirmar/ o POST /api/pagos/<id>/rechazar/. El rechazo exige motivo_rechazo. La creación responde 201 y la resolución 200. Un exceso de monto, una resolución repetida o una edición del reparto después del primer pago devuelve 409.

Las consultas de deudas devuelven saldo, disponible y estado. El saldo resta los confirmados; el disponible descuenta además los pendientes. Un rechazo libera la reserva. Los estados de deuda son pendiente, parcialmente_pagada y saldada. Cada operación bloquea primero el grupo para coordinarse con las ediciones y salidas, después la cuota para recalcular importes. El evento y el cambio se confirman en la misma transacción. El sistema registra acuerdos entre usuarios y no mueve dinero.

Para reproducir las pruebas, ejecutar docker compose exec api python manage.py test lc_api desde la raíz de la copia. La prueba concurrente abre conexiones independientes a PostgreSQL para intentar registrar dos pagos y confirmar dos veces el mismo.


## Etapa 6 — Flutter

Con Docker activo, desde appflutter ejecuta flutter run -d chrome --web-port 5173. El perfil Docker permite los orígenes locales en ese puerto. En Android usa el reenvío de puerto documentado arriba.

Desde el detalle de un grupo, el jefe puede usar Crear gasto y seleccionar qué integrante adelantó el dinero. Desde Inicio → Mis deudas, filtra por grupo y abre Por pagar, Por cobrar o Estadísticas. El saldo y el disponible vienen del backend. Las estadísticas personales suman el saldo por rol y cuentan las deudas por estado dentro del filtro activo.

Abre una deuda por pagar para registrar el monto y, opcionalmente, una nota y un comprobante de hasta 1 MiB. Como acreedor, entra a esa deuda desde Por cobrar para confirmar la recepción o rechazar indicando motivo. El historial identifica al actor y la fecha local de cada evento. Ante un envío de resultado incierto, revisa el historial actualizado antes de repetirlo.

Pruebas desde appflutter: flutter test --no-pub. Las pruebas de pantalla simulan el servicio; las pruebas de Django utilizan PostgreSQL temporal.


## Etapa 7 — Estadísticas financieras

Desde Mis deudas → Estadísticas, selecciona un grupo y el intervalo mensual. El informe abre con los últimos seis meses, incluido el actual. El resumen personal bajo el informe siempre representa los saldos actuales. La API exige token y membresía en el grupo: GET /api/grupos/<id>/estadisticas/?desde=2025-11&hasta=2026-01. Ambos meses son inclusivos y se usa America/Santiago para los límites de día. El mes en curso muestra los datos registrados hasta el momento.

Los gastos positivos se agrupan por fecha de creación. Los pagos se agrupan por fecha de confirmación. Ambas series incluyen los meses sin operaciones. En el desglose individual, adelantado identifica al pagador y asignado identifica al participante de la cuota. Los importes históricos sin pagador o sin reparto se informan por separado; pueden corresponder al mismo gasto y no deben sumarse entre sí.

Las deudas al cierre incluyen obligaciones anteriores al inicio del intervalo y deducen únicamente los abonos confirmados antes del fin. Se excluyen cuotas propias y en cero. Los períodos se reconstruyen desde los montos de gasto y cuotas conservados: la aplicación no versiona redistribuciones anteriores al primer pago. Una edición posterior de esos montos puede cambiar la reconstrucción histórica. Los informes no constituyen cierres contables inmutables.

Las pruebas del backend verifican totales, pagos posteriores al cierre, datos legados, meses vacíos y acceso. La prueba Flutter verifica la presentación de ambas series y el cambio de grupo con un servicio simulado. No se requieren migraciones.
