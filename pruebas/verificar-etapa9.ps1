$ErrorActionPreference = 'Stop'
Push-Location (Join-Path $PSScriptRoot '..')
$proyecto = 'littlecow-pruebas-' + [guid]::NewGuid().ToString('N').Substring(0,10)
function Invoke-PruebaCompose {
    docker compose -p $proyecto -f compose.yaml -f pruebas/compose.yaml @args
    if ($LASTEXITCODE -ne 0) { throw "Falló Docker Compose en $proyecto" }
}
function Confirmar-Resultado($condicion, $descripcion) {
    if (-not $condicion) { throw "Falló la comprobación: $descripcion" }
}
function Consultar-Api($ruta,$token,$datos) {
    # HTTP desde el contenedor, sin publicar un puerto ni imprimir tokens.
    $solicitud = @{ruta=$ruta;token=$token;datos=$datos} | ConvertTo-Json -Compress
    $cliente = "import sys,json,urllib.request as u; p=json.load(sys.stdin); b=p['datos']; h={'Content-Type':'application/json'}; h.update({'Authorization':'Token '+p['token']} if p['token'] else {}); q=u.Request('http://localhost:8000/api/'+p['ruta'],headers=h,data=json.dumps(b).encode() if b is not None else None); print(u.urlopen(q,timeout=15).read().decode())"
    $respuesta = $solicitud | docker compose -p $proyecto -f compose.yaml -f pruebas/compose.yaml exec -T api python -c $cliente
    if ($LASTEXITCODE) { throw "Falló la solicitud a $ruta" }
    $resultado = ConvertFrom-Json -InputObject ($respuesta -join '')
    foreach ($registro in $resultado) { Write-Output $registro }
}
function Crear-CuentaPrueba($nombre) {
    $clave = [guid]::NewGuid().ToString('N')
    $null = Consultar-Api 'register/' '' @{username=$nombre;password=$clave;correo="$nombre@example.org";sexo='Otro'}
    return (Consultar-Api 'login/' '' @{username=$nombre;password=$clave}).token
}
function Confirmar-Saldo($ruta,$saldo,$disponible) {
    $deuda = Consultar-Api $ruta $bruno $null
    Confirmar-Resultado ($deuda.saldo -eq $saldo -and $deuda.disponible -eq $disponible) "saldo $saldo y disponible $disponible"
}
try {
    Write-Output "Proyecto aislado: $proyecto"
    Invoke-PruebaCompose build api
    Invoke-PruebaCompose up -d --wait db
    Invoke-PruebaCompose run --rm api python manage.py test lc_api --verbosity 2
    Invoke-PruebaCompose run --rm api python manage.py migrate --noinput
    Invoke-PruebaCompose up -d --wait api
    $ana = Crear-CuentaPrueba 'ana'
    $bruno = Crear-CuentaPrueba 'bruno'
    $perfil = Consultar-Api 'perfil/' $ana $null
    $grupo = Consultar-Api 'crear-grupo/' $ana @{nombre='Prueba integral';ingreso_personal=100}
    $null = Consultar-Api "grupos/$($grupo.id)/agregar-integrante/" $ana @{username='bruno';ingreso_personal=100}
    $gasto = Consultar-Api 'crear-gasto/' $ana @{grupo=$grupo.id;pagador=$perfil.id;monto_total=20000;metodo_distribucion='EQUITATIVO'}
    $deudas = @(Consultar-Api "deudas/?grupo=$($grupo.id)&posicion=deudor" $bruno $null)
    Confirmar-Resultado ($deudas.Count -eq 1 -and $deudas[0].gasto -eq $gasto.id) 'origen del gasto'
    $ruta = "deudas/$($deudas[0].id)/"
    Confirmar-Saldo $ruta '10000.00' '10000.00'
    foreach ($accion in 'rechazar','confirmar') {
        $pago = Consultar-Api "${ruta}pagos/" $bruno @{monto='4000.00'}
        Confirmar-Saldo $ruta '10000.00' '6000.00'
        $null = Consultar-Api "pagos/$($pago.id)/$accion/" $ana @{motivo_rechazo='Revision de prueba'}
        if ($accion -eq 'rechazar') { Confirmar-Saldo $ruta '10000.00' '10000.00' }
    }
    Confirmar-Saldo $ruta '6000.00' '6000.00'
    $antes = @(Consultar-Api "${ruta}pagos/" $ana $null)
    Confirmar-Resultado ($antes.Count -eq 2 -and $antes[0].estado -eq 'rechazado' -and $antes[1].estado -eq 'confirmado') 'estados del historial'
    foreach ($mov in $antes) {
        Confirmar-Resultado ($mov.eventos.Count -eq 2 -and $mov.eventos.actor -contains 'ana' -and $mov.eventos.actor -contains 'bruno') 'actores del historial'
    }
    Invoke-PruebaCompose down
    Invoke-PruebaCompose up -d --wait
    $despues = @(Consultar-Api "${ruta}pagos/" $ana $null)
    Confirmar-Resultado ((ConvertTo-Json $antes -Depth 8) -ceq (ConvertTo-Json $despues -Depth 8)) 'historial persistente'
    $detalle = Consultar-Api $ruta $bruno $null
    Confirmar-Resultado ($detalle.gasto -eq $gasto.id -and $detalle.grupo -eq $grupo.id -and $detalle.monto_original -eq '10000.00') 'identificadores e importe originales'
    Confirmar-Saldo $ruta '6000.00' '6000.00'
    Write-Output "Verificado: gasto $($gasto.id), cuota $($detalle.id), pagos $($despues.id -join ', '), saldo $($detalle.saldo)."
} finally {
    try { Invoke-PruebaCompose down } finally { Pop-Location }
}
