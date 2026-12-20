from collections import defaultdict
from datetime import datetime, timezone
from decimal import Decimal
from zoneinfo import ZoneInfo

from django.db.models import F, Q, Sum
from django.db.models.functions import TruncMonth
from django.shortcuts import get_object_or_404
from rest_framework.decorators import api_view, permission_classes
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response

from .models import Grupo, GastoCompartido, CuotaGasto, Pago

ZONA = ZoneInfo('America/Santiago')


def mes_siguiente(fecha):
    return fecha.replace(year=fecha.year + (fecha.month == 12), month=fecha.month % 12 + 1)


def movimientos_mensuales(filas, fecha, campo):
    resumen = filas.annotate(mes=TruncMonth(fecha, tzinfo=ZONA)).values('mes').annotate(total=Sum(campo))
    return {r['mes'].strftime('%Y-%m'): r['total'] for r in resumen}


def dinero(valor):
    return format(valor, '.2f')


@api_view(['GET'])
@permission_classes([IsAuthenticated])
def estadisticas(request, grupo_id):
    grupo = get_object_or_404(Grupo, pk=grupo_id, integrantes__usuario=request.user)
    try:
        inicio, ultimo = [datetime.strptime(request.query_params[k], '%Y-%m').replace(tzinfo=ZONA)
                          for k in ('desde', 'hasta')]
        fin = mes_siguiente(ultimo)
        if inicio > ultimo or inicio.year < 1900:
            raise ValueError
    except (ValueError, KeyError, OverflowError):
        return Response({'error': 'Indica un intervalo válido de meses (AAAA-MM).'}, status=400)

    gastos = GastoCompartido.objects.filter(grupo=grupo, monto_total__gt=0,
                                           fecha_creacion__gte=inicio, fecha_creacion__lt=fin)
    pagos = Pago.objects.filter(cuota__gasto__grupo=grupo, estado='confirmado',
                                resuelto_en__gte=inicio, resuelto_en__lt=fin)
    gastado = movimientos_mensuales(gastos, 'fecha_creacion', 'monto_total')
    pagado = movimientos_mensuales(pagos, 'resuelto_en', 'monto')
    meses = []
    mes = inicio
    while mes < fin:
        clave = mes.strftime('%Y-%m')
        meses.append({'mes': clave, 'gastos': dinero(gastado.get(clave, 0)),
                      'pagos': dinero(pagado.get(clave, 0))})
        mes = mes_siguiente(mes)

    usuarios = defaultdict(lambda: {'adelantado': Decimal(0), 'asignado': Decimal(0)})
    sin_pagador = Decimal(0)
    for nombre, total in gastos.values('pagador__username').annotate(total=Sum('monto_total')).values_list('pagador__username', 'total'):
        if nombre is None:
            sin_pagador = total
        else:
            usuarios[nombre]['adelantado'] = total
    cuotas = CuotaGasto.objects.filter(gasto__in=gastos)
    for nombre, total in cuotas.values('usuario__username').annotate(total=Sum('monto_original')).values_list('usuario__username', 'total'):
        usuarios[nombre]['asignado'] = total

    obligaciones = CuotaGasto.objects.filter(gasto__grupo=grupo, gasto__fecha_creacion__lt=fin,
                                              monto_original__gt=0).exclude(usuario=F('gasto__pagador'))
    obligaciones = obligaciones.annotate(abonado=Sum('pagos__monto', default=0,
        filter=Q(pagos__estado='confirmado', pagos__resuelto_en__lt=fin)))
    estados = {e: {'cantidad': 0, 'saldo': Decimal(0)} for e in ('pendiente','parcialmente_pagada','saldada')}
    for monto, abono in obligaciones.values_list('monto_original','abonado'):
        estado = 'saldada' if monto == abono else ('parcialmente_pagada' if abono else 'pendiente')
        estados[estado]['cantidad'] += 1
        estados[estado]['saldo'] += monto - abono
    total = sum(gastado.values())
    return Response({'grupo': grupo.pk, 'gastos': dinero(total), 'pagos': dinero(sum(pagado.values())),
                     'sin_pagador': dinero(sin_pagador),
                     'sin_asignar': dinero(total - sum(u['asignado'] for u in usuarios.values())),
                     'usuarios': [{'usuario': n, **{k: dinero(v) for k,v in usuarios[n].items()}}
                                  for n in sorted(usuarios)],
                     'deudas': {k: {'cantidad': v['cantidad'], 'saldo': dinero(v['saldo'])} for k,v in estados.items()},
                     'meses': meses})
