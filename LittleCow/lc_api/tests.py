from decimal import Decimal
from rest_framework.test import APITestCase
from .models import Usuario, Grupo, GastoCompartido


class ApplicationFlowTests(APITestCase):
    def test_full_flow(self):
        for name in ('owner', 'member'):
            r = self.client.post('/api/register/', {'username': name, 'password': 'Test123!', 'correo': name + '@example.com', 'sexo': 'Otro'})
            self.assertEqual(r.status_code, 201, r.data)
            self.assertNotIn('password', r.data)
            self.assertTrue(Usuario.objects.get(username=name).check_password('Test123!'))
        r = self.client.post('/api/login/', {'username': 'owner', 'password': 'Test123!'})
        self.assertEqual(r.status_code, 200, r.data)
        self.client.credentials(HTTP_AUTHORIZATION='Token ' + r.data['token'])
        self.assertEqual(self.client.get('/api/perfil/').status_code, 200)
        r = self.client.post('/api/crear-grupo/', {'nombre': 'Casa', 'ingreso_personal': '100'})
        self.assertEqual(r.status_code, 201, r.data)
        group = Grupo.objects.get(id=r.data['id'])
        url = f'/api/grupos/{group.id}'
        self.assertEqual(self.client.get('/api/mis-grupos/').data[0]['id'], group.id)
        r = self.client.post('/api/crear-gasto/', {'grupo': group.id, 'monto_total': '100.01', 'metodo_distribucion': 'EQUITATIVO'})
        self.assertEqual(r.status_code, 201, r.data)
        r = self.client.post(url + '/agregar-integrante/', {'username': 'member', 'ingreso_personal': '300'})
        self.assertEqual(r.status_code, 201, r.data)
        self.assertEqual(sum(group.integrantes.values_list('monto_asignado', flat=True)), Decimal('100.01'))
        for method, extra in [('PROPORCIONAL', {}), ('PERSONALIZADO', {'porcentajes': {'owner': 60, 'member': 40}})]:
            r = self.client.post(url + '/distribuir-gasto/', {'metodo_distribucion': method, **extra}, format='json')
            self.assertEqual(r.status_code, 200, r.data)
            self.assertEqual(sum(group.integrantes.values_list('monto_asignado', flat=True)), Decimal('100.01'))
        r = self.client.patch(url + '/modificar-gasto/', {'monto_total': '200'}, format='json')
        self.assertEqual(r.status_code, 200, r.data)
        self.assertEqual(sum(group.integrantes.values_list('monto_asignado', flat=True)), Decimal('200'))
        self.client.force_authenticate(Usuario.objects.get(username='member'))
        self.assertEqual(self.client.patch(url + '/modificar-gasto/', {'monto_total': 1}).status_code, 403)
        self.assertEqual(self.client.get(f'/api/detalle-grupo/{group.id}/').status_code, 200)
        r = self.client.post(url + '/reportar/', {'reportado_username': 'owner', 'comentario': 'Prueba'})
        self.assertEqual(r.status_code, 201, r.data)
        self.assertEqual(self.client.post(url + '/salir/').status_code, 200)
        self.client.force_authenticate(Usuario.objects.get(username='owner'))
        count = GastoCompartido.objects.count()
        r = self.client.post('/api/crear-gasto/', {'grupo': group.id, 'monto_total': '50', 'metodo_distribucion': 'PERSONALIZADO', 'porcentajes': {'unknown': 100}}, format='json')
        self.assertEqual(r.status_code, 400, r.data)
        self.assertEqual(GastoCompartido.objects.count(), count)
        self.assertEqual(self.client.delete(url + '/eliminar-grupo/').status_code, 200)
