from decimal import Decimal, InvalidOperation
from rest_framework.exceptions import ValidationError


from .models import CuotaGasto


def repartir_centavos(total, pesos):
    unidades = int(total * 100)
    suma = sum(pesos)
    bases = [int(unidades * p // suma) for p in pesos]
    orden = sorted(range(len(pesos)), key=lambda i: unidades * pesos[i] % suma, reverse=True)
    for i in orden[:unidades - sum(bases)]:
        bases[i] += 1
    return [Decimal(n).scaleb(-2) for n in bases]


def distribute(group, expense, method, percentages=None):
    members = list(group.integrantes.select_related('usuario').order_by('id'))
    if expense.pagador_id and expense.cuotas.exists():
        participantes = set(expense.cuotas.values_list('usuario_id', flat=True))
        members = [m for m in members if m.usuario_id in participantes]
        if len(members) != len(participantes):
            raise ValidationError('El reparto incluye participantes que ya salieron del grupo.')
    if not members:
        raise ValidationError('No hay integrantes.')
    if method == 'EQUITATIVO':
        weights = [Decimal(1)] * len(members)
    elif method == 'PROPORCIONAL':
        weights = [m.ingreso_personal for m in members]
        if sum(weights) <= 0:
            raise ValidationError('El ingreso total debe ser mayor que cero.')
    elif method == 'PERSONALIZADO':
        if not isinstance(percentages, dict) or set(percentages) != {m.usuario.username for m in members}:
            raise ValidationError('Indica un porcentaje para cada integrante.')
        try:
            weights = [Decimal(str(percentages[m.usuario.username])) for m in members]
        except (InvalidOperation, ValueError, TypeError):
            raise ValidationError('Porcentajes inválidos.')
        if any(not p.is_finite() or p < 0 or p > 100 for p in weights) or sum(weights) != 100:
            raise ValidationError('Los porcentajes deben estar entre 0 y 100 y sumar 100.')
    else:
        raise ValidationError('Método inválido.')
    if expense.pagador_id:
        montos = repartir_centavos(expense.monto_total, weights)
        porcentajes = repartir_centavos(Decimal(100), weights)
        for miembro, monto, porcentaje in zip(members, montos, porcentajes):
            CuotaGasto.objects.update_or_create(gasto=expense, usuario=miembro.usuario,
                defaults={'monto_original': monto, 'porcentaje': porcentaje})
            miembro.monto_asignado, miembro.porcentaje = monto, porcentaje
            miembro.save(update_fields=['monto_asignado', 'porcentaje'])
        expense.metodo_distribucion = method
        expense.save(update_fields=['metodo_distribucion'])
        return
    total = sum(weights)
    assigned = Decimal('0')
    percentage_assigned = Decimal('0')
    # El integrante con mayor participación absorbe la diferencia de redondeo.
    remainder_index = weights.index(max(weights))
    order = [i for i in range(len(members)) if i != remainder_index] + [remainder_index]
    for index in order:
        member = members[index]
        last = index == remainder_index
        member.porcentaje = (100 - percentage_assigned if last else
                             (100 * weights[index] / total).quantize(Decimal('.01')))
        member.monto_asignado = (expense.monto_total - assigned if last else
                                 (expense.monto_total * weights[index] / total).quantize(Decimal('.01')))
        assigned += member.monto_asignado
        percentage_assigned += member.porcentaje
        member.save(update_fields=['porcentaje', 'monto_asignado'])
    expense.metodo_distribucion = method
    expense.save(update_fields=['metodo_distribucion'])
