## Etapa 9 — Matriz de verificación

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
