from datetime import datetime
from rest_framework.test import APITestCase
from .estadisticas import ZONA
from .models import Usuario, Grupo, IntegranteDeGrupo, GastoCompartido, CuotaGasto, Pago


class EstadisticasTests(APITestCase):
    def setUp(self):
        self.ana,self.bruno = [Usuario.objects.create(username=n, correo=n+'@example.org',sexo='Otro')
                               for n in ['ana','bruno']]
        self.grupo = Grupo.objects.create(nombre='Casa', jefe=self.ana)
        IntegranteDeGrupo.objects.create(grupo=self.grupo, usuario=self.ana, ingreso_personal=1)
        self.client.force_authenticate(self.ana)
        self.url = f'/api/grupos/{self.grupo.pk}/estadisticas/'

    def gasto(self, monto, pagador):
        g = GastoCompartido.objects.create(grupo=self.grupo, creado_por=self.ana, pagador=pagador,
                                           monto_total=monto, metodo_distribucion='EQUITATIVO')
        GastoCompartido.objects.filter(pk=g.pk).update(fecha_creacion=datetime(2025,11,1,tzinfo=ZONA))
        return g

    def test_periodos_sin_duplicaciones(self):
        gasto = self.gasto(30000,self.ana)
        self.gasto(0,None)
        cuota = CuotaGasto.objects.create(gasto=gasto,usuario=self.bruno,monto_original=10000,porcentaje=33.33)
        CuotaGasto.objects.create(gasto=gasto,usuario=self.ana,monto_original=20000,porcentaje=66.67)
        for mes,monto in [(11,4000),(12,6000)]:
            Pago.objects.create(cuota=cuota,monto=monto,estado='confirmado',resuelto_en=datetime(2025,mes,1,tzinfo=ZONA))
        Pago.objects.create(cuota=cuota,monto=100,estado='rechazado',motivo_rechazo='Prueba',resuelto_en=datetime(2025,11,1,tzinfo=ZONA))
        nov=self.client.get(self.url,{'desde':'2025-11','hasta':'2025-11'}).data
        self.assertEqual(nov['deudas']['parcialmente_pagada'],{'cantidad':1,'saldo':'6000.00'})
        self.assertEqual(nov['pagos'],'4000.00')
        r=self.client.get(self.url,{'desde':'2025-11','hasta':'2026-01'}).data
        self.assertEqual((r['gastos'],r['pagos']),('30000.00','10000.00'))
        self.assertEqual(r['usuarios'][0],{'usuario':'ana','adelantado':'30000.00','asignado':'20000.00'})
        self.assertEqual(r['deudas']['saldada']['cantidad'],1)
        self.assertEqual(r['meses'][-1],{'mes':'2026-01','gastos':'0.00','pagos':'0.00'})
        self.gasto(50,None)
        legado=self.client.get(self.url,{'desde':'2025-11','hasta':'2025-11'}).data
        self.assertEqual((legado['sin_pagador'],legado['sin_asignar']),('50.00','50.00'))

    def test_acceso_intervalo_y_grupo_vacio(self):
        params={'desde':'2025-11','hasta':'2025-11'}
        self.assertEqual(self.client.get(self.url,params).data['gastos'],'0.00')
        self.assertEqual(self.client.get(self.url,dict(params,hasta='2025-10')).status_code,400)
        self.client.force_authenticate(self.bruno)
        self.assertEqual(self.client.get(self.url,params).status_code,404)
        self.client.force_authenticate(None)
        self.assertEqual(self.client.get(self.url,params).status_code,401)
