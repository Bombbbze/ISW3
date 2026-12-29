# LittleCow
Aplicación de gastos compartidos para Ingeniería de Software III (USACH). Permite administrar grupos, repartir gastos, consultar deudas, registrar pagos parciales, confirmarlos o rechazarlos y consultar historial y estadísticas. Registra acuerdos entre usuarios; no realiza transferencias bancarias.

## 1. Ejecutar el proyecto
Requisitos: Git, Docker Desktop iniciado y Flutter instalado con soporte Chrome. Ejecutar desde la raíz del repositorio. La copia de trabajo recomendada es `LittleCow-integracion`.

En PowerShell:
```powershell
Set-Location 'C:\Users\jnach\OneDrive\Documentos\ISW3\LittleCow-integracion'
if (-not (Test-Path .env)) { Copy-Item .env.example .env }
notepad .env
```

Completar `POSTGRES_PASSWORD` y `DJANGO_SECRET_KEY` con valores privados distintos. Para generar cada valor:
```powershell
[guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N')
```
Conservar los valores si la instalación ya existe. Cambiar el archivo no cambia la contraseña de una base PostgreSQL previamente creada. `.env` está excluido de Git.

Arrancar la API y la base:
```powershell
docker compose config --quiet
docker compose build api
docker compose up -d --wait db
docker compose run --rm api python manage.py migrate --noinput
docker compose up -d --wait
docker compose ps
```

En otra terminal, iniciar la interfaz:
```powershell
Set-Location 'C:\Users\jnach\OneDrive\Documentos\ISW3\LittleCow-integracion\appflutter'
flutter pub get
flutter run -d chrome --web-port 5173
```

La API queda en http://127.0.0.1:8000/api/ y Flutter en http://localhost:5173. Registrar una cuenta desde la aplicación. En Android conectado con depuración habilitada, ejecutar `adb reverse tcp:8000 tcp:8000` y `flutter run` desde appflutter.

Para detener y reanudar:
```powershell
docker compose stop
docker compose up -d --wait
```
PostgreSQL conserva los datos en el volumen `littlecow-etapa3_datos`. Ese nombre es histórico: no significa que se ejecute una versión antigua. No usar `docker compose down -v` si se quieren conservar los datos.

## 2. Comprobar y demostrar
Desde la raíz:
```powershell
docker compose exec api python manage.py test lc_api
docker compose exec api python manage.py showmigrations lc_api
docker compose logs --tail 50 api db
docker compose build api
```
La reconstrucción debe reutilizar la capa de instalación de dependencias (`CACHED`) cuando requirements.txt no cambia. Desde appflutter ejecutar `flutter test`.

Para comprobar el flujo HTTP y la persistencia en un proyecto Docker aislado, abrir otra sesión PowerShell en la raíz:
```powershell
$env:DJANGO_SECRET_KEY = [guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N')
$env:POSTGRES_PASSWORD = [guid]::NewGuid().ToString('N')
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\pruebas\verificar-etapa9.ps1
```
Cerrar esa sesión al terminar. El script crea un volumen independiente y lo conserva para inspección.

Demostración sugerida: dos usuarios en un grupo, gasto equitativo de 20.000 con pagador explícito, deuda de 10.000, pago parcial de 4.000 confirmado por el acreedor y saldo final de 6.000. Mostrar rechazo con motivo, historial y estadísticas. El deudor no puede confirmar su propio pago. Los pendientes reservan importe; solo los confirmados reducen el saldo.

Última verificación (29/12/2026): API Gunicorn y PostgreSQL saludables, 7 pruebas Django aprobadas; Flutter tuvo 4 pruebas aprobadas y una carga bloqueada por Application Control de Windows. La suite Flutter completa y el ensayo manual siguen pendientes. El perfil de producción pasó `check --deploy` con una clave temporal segura, no con la clave local de demostración.

## 3. Arquitectura y despliegue
Flutter/Dart consume una API REST Django/DRF/Python servida por Gunicorn; PostgreSQL 16 almacena los datos. WhiteNoise sirve archivos estáticos. Docker Compose administra la red, salud y volumen. La imagen usa un usuario sin privilegios y copia dependencias antes del código para aprovechar la caché.

```mermaid
flowchart LR
  F[Flutter Web / Android] --> A[API: Gunicorn + Django]
  A --> B[PostgreSQL 16]
  B --> V[Volumen persistente]
```

```mermaid
erDiagram
  Usuario ||--o{ Grupo : dirige
  Usuario ||--o{ IntegranteDeGrupo : participa
  Grupo ||--o{ IntegranteDeGrupo : contiene
  Grupo ||--o{ GastoCompartido : registra
  Usuario o|--o{ GastoCompartido : adelanta
  GastoCompartido ||--o{ CuotaGasto : distribuye
  Usuario ||--o{ CuotaGasto : debe
  CuotaGasto ||--o{ Pago : recibe
  Pago ||--o{ EventoFinanciero : documenta
  Usuario ||--o{ EventoFinanciero : actua
  IntegranteDeGrupo ||--o{ Reporte : recibe
  IntegranteDeGrupo ||--o{ Reporte : emite
```

Referencia para piloto, pendiente de pruebas de carga: host Linux de 2 vCPU, 4 GB RAM y 30 GB SSD. Windows/macOS usan Docker Desktop para desarrollo.

**Publicación en Internet:** requiere dominio, certificado y proxy TLS de confianza frente a la API, además de respaldos externos. En .env configurar `PUBLIC_HOST=api.ejemplo.cl`, `PUBLIC_ORIGIN=https://app.ejemplo.cl` y una clave aleatoria nueva. El proxy debe reemplazar X-Forwarded-Proto por su propio valor. Con esos requisitos resueltos:
```powershell
docker compose -f compose.yaml -f compose.production.yaml run --rm api python manage.py migrate --noinput
docker compose -f compose.yaml -f compose.production.yaml run --rm api python manage.py check --deploy
docker compose -f compose.yaml -f compose.production.yaml up -d --build --wait
```
Para el cliente remoto, usar `--dart-define=API_URL=https://api.ejemplo.cl/api` al ejecutar o compilar Flutter. El perfil activa cookies seguras, redirección HTTPS y HSTS; la API permanece enlazada a localhost y PostgreSQL no publica puertos. El dominio de ejemplo no es un despliegue existente. Consultar la [lista de despliegue de Django](https://docs.djangoproject.com/en/5.2/howto/deployment/checklist/).

Respaldo desde la raíz, guardándolo después en un lugar privado externo:
```powershell
docker compose exec -T db pg_dump -U littlecow -d littlecow -Fc -f /tmp/littlecow.dump
docker compose cp db:/tmp/littlecow.dump ./littlecow.dump
```
Probar la restauración en una base aislada. Un volumen persistente no sustituye un respaldo.

## 4. Preparar la entrega del profesor
Presentación: **7 de enero de 2027, 25 minutos**. Completar nombres de integrantes en el informe y las diapositivas.

| Tema | Contenido preparado / acción del grupo |
|---|---|
| Justificación y cliente | Reducir cálculos manuales y dar trazabilidad a gastos entre estudiantes, hogares o grupos pequeños. Validar esta propuesta con el cliente real. |
| Reformulaciones | Evolución a contenedores, cuotas, pagos e historial. Incorporar las observaciones reales del avance y explicar la respuesta a cada una. |
| Arquitectura | Mostrar los diagramas, servicios, hardware de referencia y cambios respecto al prototipo manual. Flutter se ejecuta fuera de Docker. |
| Metodología Git | Mostrar ramas, commits y PR reales con `git log --graph --oneline --all`; contrastar con la metodología comprometida al inicio. |
| Presupuesto | Validar los supuestos de la tabla siguiente y explicar el costo de operar contenedores. |
| Prototipo y pruebas | Ejecutar el escenario de la sección 2 y mostrar resultados actuales. |
| Informe e IA | Revisar esta declaración, incluir prompts y enviar el informe antes de la presentación. |

Presupuesto de planificación en CLP, **supuestos sin cotización ni gasto ejecutado**: inicio $260.000 (24 horas a $10.000 + $20.000 de reserva). Mensual: servidor $20.000, respaldos $5.000, dominio $1.250 y mantención $40.000; con 20% de contingencia, $79.500/mes. Primer año $1.214.000. Excluye impuestos, equipos y desarrollo previo. Validar con proveedores antes de contratar. Docker agrega preparación y operación; no hay ahorro medido frente al prototipo.

Distribución del tiempo: problema y cliente 3 min, reformulaciones 3 min, arquitectura y presupuesto 4 min, Git 4 min, Docker 3 min, demostración 6 min y pruebas/IA/cierre 2 min. Todos los integrantes deben poder explicar los puntos individualmente.

### Uso de IA en este trabajo
Borrador para revisión del grupo. Herramienta: Codex en ChatGPT; modelo informado para esta sesión: GPT-6.1-sol. Las versiones de interacciones anteriores no son verificables aquí.

Prompts representativos: “puedes hacer que el proyecto use eso?” (guía de capas), “cumple todas las cosas faltantes porfavor” y “solo quiero que haya un read me en el proyecto…”. Se incorporaron código, configuración y texto generados; este README fue condensado por IA a partir de la documentación previa. Las orientaciones de integración se usaron como insumo para ejecutar comandos.

Verificación: contraste con la pauta del profesor, código e historial Git, documentación oficial de Django, construcción Docker, pruebas y comprobaciones descritas arriba. Partes asistidas por IA: configuración de despliegue, instrucciones, arquitectura, presupuesto por supuestos y guion. Antes de entregar, el grupo debe declarar qué textos copió, modificó o usó como insumo, agregar otras interacciones relevantes y comprobar los resultados. Los nombres, comentarios del profesor y validaciones del cliente todavía requieren información real.


