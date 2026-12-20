from decimal import Decimal

from django.db import transaction
from django.http import HttpResponse
from django.shortcuts import get_object_or_404
from django.utils import timezone
from rest_framework import serializers
from rest_framework.decorators import api_view, permission_classes
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response

from .models import CuotaGasto, EventoFinanciero, Grupo, Pago
from .views import deudas_visibles


class SolicitudPago(serializers.Serializer):
    monto = serializers.DecimalField(max_digits=10, decimal_places=2, min_value=Decimal('0.01'))
    observaciones = serializers.CharField(required=False, allow_blank=True, max_length=2000)
    comprobante = serializers.FileField(required=False)

    def validate_comprobante(self, archivo):
        if archivo.size > 1024 * 1024:
            raise serializers.ValidationError('El comprobante admite hasta 1 MiB.')
        return archivo.read()


class Rechazo(serializers.Serializer):
    motivo_rechazo = serializers.CharField(max_length=2000)


def cuota_visible(usuario, cuota_id, bloquear=False):
    visibles = deudas_visibles(usuario)
    if bloquear:
        # Las ediciones del reparto y de membresía también bloquean primero el grupo.
        grupo_id = get_object_or_404(visibles, pk=cuota_id).gasto.grupo_id
        Grupo.objects.select_for_update().get(pk=grupo_id)
        get_object_or_404(CuotaGasto.objects.select_for_update(), pk=cuota_id)
    return get_object_or_404(visibles, pk=cuota_id)


def representar(pago):
    return {'id': pago.pk, 'cuota': pago.cuota_id, 'monto': format(pago.monto, '.2f'),
            'estado': pago.estado, 'registrado_en': pago.registrado_en,
            'resuelto_en': pago.resuelto_en, 'observaciones': pago.observaciones,
            'motivo_rechazo': pago.motivo_rechazo,
            'eventos': [{'tipo': e.tipo, 'actor': e.actor.username, 'fecha': e.ocurrido_en}
                        for e in pago.eventos.all()]}


@api_view(['GET', 'POST'])
@permission_classes([IsAuthenticated])
@transaction.atomic
def movimientos(request, cuota_id):
    cuota = cuota_visible(request.user, cuota_id, bloquear=request.method == 'POST')
    if request.method == 'GET':
        pagos = cuota.pagos.defer('comprobante').prefetch_related('eventos__actor').order_by('pk')
        return Response([representar(pago) for pago in pagos])
    if request.user.pk != cuota.usuario_id:
        return Response({'error': 'Solo el deudor puede registrar el pago'}, status=403)
    solicitud = SolicitudPago(data=request.data)
    solicitud.is_valid(raise_exception=True)
    datos = solicitud.validated_data
    if datos['monto'] > cuota.monto_original - cuota.confirmado - cuota.reservado:
        return Response({'error': 'Monto superior al disponible'}, status=409)
    pago = Pago.objects.create(cuota=cuota, **datos)
    EventoFinanciero.objects.create(pago=pago, actor=request.user, tipo='registrado')
    return Response(representar(pago), status=201)


@api_view(['POST'])
@permission_classes([IsAuthenticated])
@transaction.atomic
def resolver(request, pago_id, accion):
    if accion not in ('confirmar', 'rechazar'):
        return Response(status=404)
    pago = get_object_or_404(Pago.objects.defer('comprobante'), pk=pago_id,
                             cuota__in=deudas_visibles(request.user).values('pk'))
    cuota = cuota_visible(request.user, pago.cuota_id, bloquear=True)
    if cuota.gasto.pagador_id != request.user.pk:
        return Response({'error': 'Solo el acreedor puede resolver el pago'}, status=403)
    pago = Pago.objects.defer('comprobante').get(pk=pago_id)
    if pago.estado != 'pendiente':
        return Response({'error': 'El pago ya fue resuelto'}, status=409)
    if accion == 'rechazar':
        rechazo = Rechazo(data=request.data)
        rechazo.is_valid(raise_exception=True)
        pago.motivo_rechazo = rechazo.validated_data['motivo_rechazo']
        pago.estado = 'rechazado'
    else:
        pago.estado = 'confirmado'
    pago.resuelto_en = timezone.now()
    pago.save(update_fields=['estado', 'motivo_rechazo', 'resuelto_en'])
    EventoFinanciero.objects.create(pago=pago, actor=request.user, tipo=pago.estado)
    return Response(representar(pago))


@api_view(['GET'])
@permission_classes([IsAuthenticated])
def comprobante(request, pago_id):
    pago = get_object_or_404(Pago, pk=pago_id, cuota__in=deudas_visibles(request.user).values('pk'),
                             comprobante__isnull=False)
    respuesta = HttpResponse(bytes(pago.comprobante), content_type='application/octet-stream')
    respuesta['Content-Disposition'] = 'attachment; filename="comprobante"'
    return respuesta
