# LittleCow · Ingeniería de Software III

LittleCow administra gastos compartidos. El prototipo ya permitía crear grupos, incorporar integrantes y repartir gastos de forma equitativa, proporcional al ingreso o mediante porcentajes personalizados. La ampliación permite responder tres preguntas sobre una cuota: quién debe pagarla, quién adelantó el dinero y cuánto queda por pagar después de las confirmaciones.

## Contenido

- [Arquitectura y responsabilidades](#arquitectura-y-responsabilidades)
- [Ejecución con Docker](#entorno-docker-de-desarrollo)
- [Ejecución local](#ejecución-local)
- [Modelo de datos](#modelo-de-datos-de-littlecow)
- [Pruebas y verificación](#pruebas-y-verificación)
- [Evidencias y control de versiones](#evidencias-y-control-de-versiones)

## Del reparto vigente a una obligación por gasto

En el prototipo, cada membresía guardaba un porcentaje y un monto asignado. Al distribuir un segundo gasto, el sistema actualizaba esos mismos campos. El primer gasto conservaba su total y su autor, pero se perdía el detalle de cuánto correspondía a cada integrante. Además, registrar un gasto y adelantar el dinero son dos acciones que pueden realizar personas diferentes.

La ampliación conserva el grupo, la membresía y el gasto, añade un pagador explícito y guarda una cuota por persona y gasto. Si Ana adelanta $20.000 y comparte el gasto a partes iguales con Bruno, se crean dos cuotas de $10.000. La de Bruno identifica una deuda con Ana. La participación de Ana permite conciliar el total. Los gastos anteriores sin pagador explícito conservan su información y quedan fuera de los cobros.

Cuando Bruno solicita registrar $4.000, su saldo sigue en $10.000 y su disponible baja a $6.000. Si Ana rechaza la solicitud, el disponible vuelve a $10.000. Si la confirma, el saldo baja a $6.000. Los eventos conservan quién registró o resolvió el pago y cuándo. La aplicación registra el acuerdo entre participantes; el intercambio de dinero ocurre fuera del sistema.

## Arquitectura y responsabilidades

| Componente | Papel en el prototipo | Ampliación |
|---|---|---|
| Flutter | Registro, acceso y administración de grupos y gastos mediante servicios HTTP | Selección del pagador, consulta de deudas, registro y resolución de pagos, historial y gráficos |
| Django REST Framework | Autenticación por token, permisos por grupo y cálculo del reparto | Persistencia de cuotas, verificación del deudor y acreedor, transacciones de pago y agregación de estadísticas |
| PostgreSQL | Persistencia relacional configurada en Django | Restricciones de integridad, historial financiero y bloqueo durante operaciones concurrentes |
| Docker Compose | El prototipo disponía de ejecución local | Servicios de Django y PostgreSQL, comprobaciones de salud y volumen persistente. Flutter se ejecuta aparte |

Al registrar o resolver pagos, el backend bloquea primero el grupo y luego la cuota dentro de una transacción. El cambio de estado y el evento se confirman juntos. Los informes agrupan gastos por fecha de creación y pagos por fecha de confirmación. Así, un pago cancela parte de una deuda sin aumentar el gasto del grupo.

## Alcance de los resultados

El modelo admite un pagador por gasto. El reparto puede modificarse antes del primer pago y el sistema conserva la última versión. Por ello, los informes históricos pueden reflejar una redistribución posterior. Las pruebas verificaron el flujo HTTP con PostgreSQL y las pantallas mediante pruebas de widgets. La ejecución manual en un dispositivo Android sigue pendiente.

## Ejecución local

Ejecuta los comandos de esta sección desde la carpeta LittleCow.

Crea primero el entorno con python -m venv .venv. Después instala las dependencias y arranca el backend.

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

Desde la raíz de esta copia, configura `.env` tomando `.env.example` como referencia. Usa dos valores aleatorios privados distintos. Crea tu archivo .env local con estos valores. Git excluye ese archivo.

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

## Modelo de datos de LittleCow

Los diagramas muestran las entidades del dominio, todas sus claves primarias y foráneas y los atributos principales del reparto. Las tablas internas de Django se omiten. En Mermaid, `||` representa exactamente uno, `o|` cero o uno y `o{` cero o muchos.

## A. Prototipo

```mermaid
erDiagram
    Usuario ||--o{ Grupo : dirige
    Usuario ||--o{ IntegranteDeGrupo : participa
    Grupo ||--o{ IntegranteDeGrupo : contiene
    Grupo ||--o{ GastoCompartido : registra
    Usuario ||--o{ GastoCompartido : crea
    IntegranteDeGrupo ||--o{ Reporte : presenta
    IntegranteDeGrupo ||--o{ Reporte : recibe
    Usuario {
        bigint id PK
        string username UK
        string correo UK
    }
    Grupo {
        bigint id PK
        bigint jefe_id FK
    }
    IntegranteDeGrupo {
        bigint id PK
        bigint grupo_id FK
        bigint usuario_id FK
        decimal ingreso_personal
        decimal porcentaje
        decimal monto_asignado
    }
    Reporte {
        bigint id PK
        bigint reportador_id FK
        bigint integrante_reportado_id FK
    }
    GastoCompartido {
        bigint id PK
        bigint grupo_id FK
        bigint creado_por_id FK
        decimal monto_total
        string metodo_distribucion
    }
```

La pareja usuario–grupo es única en IntegranteDeGrupo. La primera migración creó las cinco entidades y la segunda retiró la unicidad de sexo en Usuario.

## B. Propuesta de la etapa 2

```mermaid
erDiagram
    Usuario ||--o{ Grupo : dirige
    Usuario ||--o{ IntegranteDeGrupo : participa
    Grupo ||--o{ IntegranteDeGrupo : contiene
    Grupo ||--o{ GastoCompartido : registra
    Usuario ||--o{ GastoCompartido : crea
    IntegranteDeGrupo ||--o{ Reporte : presenta
    IntegranteDeGrupo ||--o{ Reporte : recibe
    Usuario {
        bigint id PK
        string username UK
        string correo UK
    }
    Grupo {
        bigint id PK
        bigint jefe_id FK
    }
    IntegranteDeGrupo {
        bigint id PK
        bigint grupo_id FK
        bigint usuario_id FK
        decimal ingreso_personal
        decimal porcentaje
        decimal monto_asignado
    }
    Reporte {
        bigint id PK
        bigint reportador_id FK
        bigint integrante_reportado_id FK
    }
    GastoCompartido {
        bigint id PK
        bigint grupo_id FK
        bigint creado_por_id FK
        bigint pagador_id FK
        decimal monto_total
        string metodo_distribucion
    }
    Usuario o|--o{ GastoCompartido : adelanta
    GastoCompartido ||--o{ CuotaGasto : distribuye
    Usuario ||--o{ CuotaGasto : asume
    CuotaGasto ||--o{ Pago : recibe
    Usuario ||--o{ EventoFinanciero : actua
    GastoCompartido ||--o{ EventoFinanciero : registra
    Pago o|--o{ EventoFinanciero : origina
    CuotaGasto {
        bigint id PK
        bigint gasto_id FK
        bigint usuario_id FK
        decimal monto_original
        decimal porcentaje
    }
    Pago {
        bigint id PK
        bigint cuota_id FK
        decimal monto
        string estado
        datetime registrado_en
        datetime resuelto_en
        text observaciones
        text motivo_rechazo
        string comprobante
    }
    EventoFinanciero {
        bigint id PK
        bigint actor_id FK
        bigint pago_id FK
        bigint gasto_id FK
        json detalle
        string tipo
        datetime ocurrido_en
    }
```

Las tres entidades nuevas son CuotaGasto, Pago y EventoFinanciero. Se propuso conservar el grupo y el acreedor de cada deuda a través del gasto. El diseño contemplaba eventos vinculados directamente al gasto, con pago opcional y detalle de modificaciones.

## C. Implementación integrada

```mermaid
erDiagram
    Usuario ||--o{ Grupo : dirige
    Usuario ||--o{ IntegranteDeGrupo : participa
    Grupo ||--o{ IntegranteDeGrupo : contiene
    Grupo ||--o{ GastoCompartido : registra
    Usuario ||--o{ GastoCompartido : crea
    IntegranteDeGrupo ||--o{ Reporte : presenta
    IntegranteDeGrupo ||--o{ Reporte : recibe
    Usuario {
        bigint id PK
        string username UK
        string correo UK
    }
    Grupo {
        bigint id PK
        bigint jefe_id FK
    }
    IntegranteDeGrupo {
        bigint id PK
        bigint grupo_id FK
        bigint usuario_id FK
        decimal ingreso_personal
        decimal porcentaje
        decimal monto_asignado
    }
    Reporte {
        bigint id PK
        bigint reportador_id FK
        bigint integrante_reportado_id FK
    }
    GastoCompartido {
        bigint id PK
        bigint grupo_id FK
        bigint creado_por_id FK
        bigint pagador_id FK
        decimal monto_total
        string metodo_distribucion
    }
    Usuario o|--o{ GastoCompartido : adelanta
    GastoCompartido ||--o{ CuotaGasto : distribuye
    Usuario ||--o{ CuotaGasto : asume
    CuotaGasto ||--o{ Pago : recibe
    Usuario ||--o{ EventoFinanciero : actua
    Pago ||--o{ EventoFinanciero : origina
    CuotaGasto {
        bigint id PK
        bigint gasto_id FK
        bigint usuario_id FK
        decimal monto_original
        decimal porcentaje
    }
    Pago {
        bigint id PK
        bigint cuota_id FK
        decimal monto
        string estado
        datetime registrado_en
        datetime resuelto_en
        text observaciones
        text motivo_rechazo
        binary comprobante
    }
    EventoFinanciero {
        bigint id PK
        bigint actor_id FK
        bigint pago_id FK
        string tipo
        datetime ocurrido_en
    }
```

| Decisión | Resultado en el código |
|---|---|
| Migración 0003 | Añade pagador opcional a GastoCompartido y crea CuotaGasto. Impone unicidad por gasto y usuario, importe no negativo y porcentaje entre 0 y 100. Los registros anteriores se conservan sin inventar su pagador. |
| Migración 0004 | Crea Pago y EventoFinanciero. El importe debe ser positivo. El estado determina si corresponde fecha de resolución y si es obligatorio un motivo de rechazo. Una restricción impide guardar dos eventos de resolución para un pago. |
| Historial | Cada evento implementado requiere pago y actor. El gasto se obtiene siguiendo pago → cuota → gasto. El historial cubre registro, confirmación y rechazo. Las ediciones de reparto anteriores al primer pago carecen de historial de versiones. |
| Comprobante | La propuesta contemplaba una referencia a archivo. La implementación almacena el contenido binario opcional en PostgreSQL con un límite de 1 MiB en la API, por lo que se incluye en el respaldo de la base. |
| Saldo y disponible | El saldo resta pagos confirmados al monto original. El disponible descuenta además los pendientes. El backend calcula ambos al consultar. |

[Modelos Django](LittleCow/lc_api/models.py) · [Migraciones](LittleCow/lc_api/migrations/) · [Operaciones de pago](LittleCow/lc_api/pagos.py)

## Pruebas y verificación

Desde la raíz del repositorio, con Docker Desktop activo, ejecuta el siguiente bloque en una nueva sesión de PowerShell. Las dos variables proporcionan credenciales temporales al entorno de pruebas. Cierra esa sesión al terminar.

```powershell
$env:DJANGO_SECRET_KEY = [guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N')
$env:POSTGRES_PASSWORD = [guid]::NewGuid().ToString('N')
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\pruebas\verificar-etapa9.ps1
```

El script crea un proyecto Compose con nombre único, usa PostgreSQL 16 y ejecuta siete casos Django con verbosidad 2. Después migra la base aislada y envía peticiones HTTP a Django desde el contenedor. Recrea ambos contenedores con el mismo volumen y compara el historial. Al finalizar retira los contenedores y conserva el volumen. Cada ejecución crea un volumen diferente.

Para las cinco pruebas de widgets, desde appflutter:

```powershell
flutter test --no-pub
```

| Requisito | Caso ejecutado | Resultado observado |
|---|---|---|
| 1. Registro de gastos | test_full_flow y flujo HTTP | Gasto creado con y sin pagador explícito. |
| 2. Cálculo de deudas | test_origen_saldo_permisos_y_filtros y HTTP | De un gasto de 20.000 entre dos personas resulta una deuda de 10.000. |
| 3. Registro de pagos | test_ciclo y HTTP | Un pago pendiente de 4.000 deja 6.000 disponibles. |
| 4. Pagos parciales | test_ciclo y HTTP | Confirmar 4.000 deja la obligación parcialmente pagada. |
| 5. Confirmación | test_ciclo y HTTP | El acreedor confirma y el historial registra la operación. |
| 6. Rechazo | test_ciclo y HTTP | El rechazo exige motivo y libera la reserva completa. |
| 7. Doble confirmación | test_ciclo y test_solicitudes_y_confirmaciones_concurrentes | La segunda resolución devuelve 409. |
| 8. Monto excesivo | test_ciclo | Pedir 61 con 60 disponibles devuelve 409. |
| 9. Permisos | test_ciclo y test_origen_saldo_permisos_y_filtros | El deudor no puede confirmar (403). Un tercero no puede obtener el historial ni el comprobante (404). |
| 10. Concurrencia | test_solicitudes_y_confirmaciones_concurrentes | Dos solicitudes concurrentes devuelven 201 y 409; dos confirmaciones devuelven 200 y 409. Ejecutado en PostgreSQL. |
| 11. Actualización de saldo | test_ciclo y HTTP | Saldo 10.000 al solicitar y rechazar; saldo 6.000 después de confirmar el segundo pago. |
| 12. Persistencia Docker | Flujo HTTP antes y después de recrear los servicios | Se conservan la cuota, el gasto, los dos pagos, importes, fechas, actores y estados. |
| 13. Compatibilidad | test_full_flow y suite Flutter | Pasaron el flujo original del backend y las cinco pruebas de widgets. |

La suite Django incluye también los casos de estadísticas. Los widgets usan servicios simulados cuando corresponde. La verificación HTTP usa Django y PostgreSQL reales en Docker; el alcance no incluye interacción manual en Android. DRF emitió el aviso preexistente sobre el tipo de min_value.

Ejecución del 20 de diciembre de 2026. El proyecto littlecow-pruebas-2806410455 recuperó el gasto 2, la cuota 2 y los pagos 1 y 2, con saldo 6000.00. El primer intento se detuvo por la lectura de listas JSON en PowerShell. Tras corregir el script se repitió el escenario completo en un volumen nuevo.

## Evidencias y control de versiones

El proyecto de ISW3 conserva el historial del prototipo. Los cambios se desarrollaron en una copia independiente y se integraron posteriormente en siete ramas. Cada Pull Request identifica el alcance de la integración y su revisión en GitHub.

| PR | Cambio integrado | Evidencia |
|---|---|---|
| [#1](https://github.com/Bombbbze/ISW3/pull/1) | Base del prototipo | Registro, grupos y gastos. Una prueba Django con SQLite y dos pruebas Flutter. |
| [#2](https://github.com/Bombbbze/ISW3/pull/2) | Docker | Construcción de la imagen, conexión a PostgreSQL y aplicación de las dos migraciones iniciales. |
| [#3](https://github.com/Bombbbze/ISW3/pull/3) | Deudas | Pruebas de reparto, pertenencia, origen de la obligación y compatibilidad con gastos anteriores. |
| [#4](https://github.com/Bombbbze/ISW3/pull/4) | Pagos e historial | Pruebas de confirmación, rechazo, permisos y solicitudes concurrentes en PostgreSQL. |
| [#5](https://github.com/Bombbbze/ISW3/pull/5) | Interfaces Flutter | Cuatro pruebas Flutter, cinco de Django y compilación web. |
| [#6](https://github.com/Bombbbze/ISW3/pull/6) | Estadísticas | Verificación de períodos, totales sin duplicaciones y acceso por grupo. Siete pruebas Django y cinco Flutter. |
| [#7](https://github.com/Bombbbze/ISW3/pull/7) | Pruebas integrales | Flujo HTTP con dos cuentas y comparación de los datos financieros antes y después de recrear los contenedores. |

La integración final quedó en `ac41fa9`. Los resultados corresponden a ejecuciones locales documentadas. El flujo integral se ejecutó sobre un proyecto Docker independiente con un volumen propio. Tras rechazar un pago y confirmar otro, se conservaron los identificadores, el historial y el saldo de $6.000.

Para repetir la comprobación desde un clon, sigue los comandos de la [matriz de verificación](#pruebas-y-verificacion). Para ubicar las integraciones en Git, ejecuta `git log --first-parent --merges --oneline` desde la raíz del repositorio. Un merge acredita la incorporación del código; la matriz identifica las comprobaciones funcionales ejecutadas.

## Recursos de Flutter

La documentación de Flutter está disponible en https://docs.flutter.dev/. Las imágenes de inicio de iOS se encuentran en appflutter/ios/Runner/Assets.xcassets/LaunchImage.imageset. Para cambiarlas, abre appflutter/ios/Runner.xcworkspace en Xcode y edita Runner/Assets.xcassets.
