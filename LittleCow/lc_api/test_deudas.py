from decimal import Decimal
from rest_framework.test import APITestCase
from .models import Grupo, Usuario, IntegranteDeGrupo, CuotaGasto


class DeudasTests(APITestCase):
    def setUp(self):
        self.personas = [Usuario.objects.create(username=n, correo=n+'@example.com', sexo='Otro')
                         for n in ['ana', 'bruno', 'carla', 'externo']]
        self.ana, self.bruno, self.carla, self.externo = self.personas
        self.grupo = Grupo.objects.create(nombre='Casa', jefe=self.ana)
        for u in self.personas[:3]:
            IntegranteDeGrupo.objects.create(usuario=u, grupo=self.grupo, ingreso_personal=100)
        self.client.force_authenticate(self.ana)

    def crear(self, monto='30000', **extra):
        return self.client.post('/api/crear-gasto/', {
            'grupo': self.grupo.pk, 'monto_total': monto, 'metodo_distribucion': 'EQUITATIVO',
            **extra}, format='json')

    def test_origen_saldo_permisos_y_filtros(self):
        gasto = self.crear(pagador=self.bruno.pk)
        self.assertEqual(gasto.status_code, 201)
        self.assertEqual(self.crear('600', pagador=self.ana.pk).status_code, 201)
        self.client.force_authenticate(self.bruno)
        filas = self.client.get('/api/deudas/', {'posicion':'acreedor', 'grupo':self.grupo.pk}).data
        self.assertEqual({x['deudor'] for x in filas}, {'ana','carla'})
        self.assertEqual([(x['saldo'], x['gasto']) for x in filas], [('10000.00', gasto.data['id'])]*2)
        detalle = '/api/deudas/%s/' % filas[0]['id']
        self.assertEqual(self.client.get(detalle).status_code, 200)
        self.assertEqual(self.client.get('/api/deudas/', {'grupo':self.grupo.pk+1}).data, [])
        self.client.force_authenticate(self.carla)
        self.assertEqual(self.client.get(detalle).status_code, 404)
        self.assertEqual(len(self.client.get('/api/deudas/', {'posicion':'deudor'}).data), 2)
        self.client.force_authenticate(self.externo)
        self.assertEqual(self.client.get('/api/deudas/').data, [])
        self.assertEqual(self.client.get(detalle).status_code, 404)
        self.client.force_authenticate(None)
        self.assertEqual(self.client.get('/api/deudas/').status_code, 401)

    def test_legado_redondeo_y_proteccion(self):
        self.assertEqual(self.crear().status_code, 201)
        self.assertEqual(self.crear(pagador=self.externo.pk).status_code, 400)
        self.assertFalse(CuotaGasto.objects.exists())
        self.assertEqual(self.crear('0.02', pagador=self.carla.pk).status_code, 201)
        self.assertEqual(list(CuotaGasto.objects.order_by('usuario_id').values_list(
            'monto_original', flat=True)), [Decimal('0.01'), Decimal('0.01'), Decimal('0')])
        url = '/api/grupos/%s/' % self.grupo.pk
        self.assertEqual(self.client.post(url+'agregar-integrante/', {
            'username':'externo','ingreso_personal':100}).status_code, 201)
        self.assertEqual(CuotaGasto.objects.count(), 3)
        self.assertEqual(self.client.delete(url+'eliminar-grupo/').status_code, 409)
        self.client.force_authenticate(self.bruno)
        self.assertEqual(self.client.post(url+'salir/').status_code, 409)
