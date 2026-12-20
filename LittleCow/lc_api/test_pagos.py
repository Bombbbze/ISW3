from concurrent.futures import ThreadPoolExecutor
from threading import Barrier
from unittest import skipUnless

from django.core.files.uploadedfile import SimpleUploadedFile
from django.db import connection, connections
from rest_framework.test import APIClient, APITransactionTestCase

from .models import Usuario, Grupo, IntegranteDeGrupo, GastoCompartido, CuotaGasto


class PagosTests(APITransactionTestCase):
    def setUp(self):
        self.a, self.b, self.c = [
            Usuario.objects.create(username=n, correo=n+'@example.org', sexo='Otro')
            for n in ['ana', 'bruno', 'carla']]
        self.grupo = Grupo.objects.create(nombre='Casa', jefe=self.a)
        for u in (self.a, self.b):
            IntegranteDeGrupo.objects.create(usuario=u, grupo=self.grupo, ingreso_personal=100)
        gasto = GastoCompartido.objects.create(grupo=self.grupo, creado_por=self.a, pagador=self.a,
                                               monto_total=200, metodo_distribucion='EQUITATIVO')
        cuota = CuotaGasto.objects.create(usuario=self.b, gasto=gasto, porcentaje=50, monto_original=100)
        self.detalle = f'/api/deudas/{cuota.pk}/'
        self.url = self.detalle+'pagos/'
        self.client.force_authenticate(self.b)

    def test_ciclo(self):
        self.assertEqual(self.client.post(self.url, {'monto':0}).status_code, 400)
        r = self.client.post(self.url, {'monto':40, 'comprobante':SimpleUploadedFile('foto', b'abc')})
        self.assertEqual(r.status_code, 201)
        pago = '/api/pagos/%s/' % r.data['id']
        self.assertEqual(self.client.get(self.detalle).data['disponible'], '60.00')
        self.assertEqual(self.client.get(self.detalle).data['saldo'], '100.00')
        self.assertEqual(self.client.post(self.url, {'monto':61}).status_code, 409)
        self.assertEqual(self.client.post(pago+'confirmar/').status_code, 403)
        self.client.force_authenticate(self.c)
        self.assertEqual(self.client.get(self.url).status_code, 404)
        self.assertEqual(self.client.get(pago+'comprobante/').status_code, 404)
        self.client.force_authenticate(self.a)
        self.assertEqual(self.client.get(pago+'comprobante/').content, b'abc')
        self.assertEqual(self.client.post(self.url, {'monto':1}).status_code, 403)
        self.assertEqual(self.client.patch(f'/api/grupos/{self.grupo.pk}/modificar-gasto/', {'monto_total':300}).status_code, 409)
        self.assertEqual(self.client.post(pago+'confirmar/').status_code, 200)
        self.assertEqual(self.client.post(pago+'confirmar/').status_code, 409)
        self.assertEqual(self.client.get(self.detalle).data['estado'], 'parcialmente_pagada')
        for accion in ['rechazar', 'confirmar']:
            self.client.force_authenticate(self.b)
            r = self.client.post(self.url, {'monto':60})
            self.assertEqual(r.status_code, 201)
            self.client.force_authenticate(self.a)
            ruta = f"/api/pagos/{r.data['id']}/{accion}/"
            if accion == 'rechazar':
                self.assertEqual(self.client.post(ruta).status_code, 400)
            self.assertEqual(self.client.post(ruta, {'motivo_rechazo':'Sin recepción'}).status_code, 200)
        self.assertEqual(self.client.get(self.detalle).data['estado'], 'saldada')
        historial = self.client.get(self.url).data
        self.assertEqual([p['estado'] for p in historial], ['confirmado','rechazado','confirmado'])
        self.assertTrue(all(len(p['eventos']) == 2 for p in historial))

    @skipUnless(connection.vendor == 'postgresql', 'Requiere bloqueo de filas PostgreSQL')
    def test_solicitudes_y_confirmaciones_concurrentes(self):
        def simultaneas(usuario, ruta, datos):
            barrera = Barrier(2)
            def enviar(_):
                try:
                    cliente = APIClient()
                    cliente.force_authenticate(usuario)
                    barrera.wait(timeout=10)
                    return cliente.post(ruta, datos)
                finally:
                    connections.close_all()
            with ThreadPoolExecutor(max_workers=2) as executor:
                return list(executor.map(enviar, range(2)))
        respuestas = simultaneas(self.b, self.url, {'monto':80})
        self.assertEqual(sorted(r.status_code for r in respuestas), [201,409])
        pago = next(r.data['id'] for r in respuestas if r.status_code == 201)
        respuestas = simultaneas(self.a, f'/api/pagos/{pago}/confirmar/', {})
        self.assertEqual(sorted(r.status_code for r in respuestas), [200,409])
        self.assertEqual(self.client.get(self.detalle).data['saldo'], '20.00')
