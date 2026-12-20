from rest_framework import status, generics
from rest_framework.views import APIView
from rest_framework.response import Response
from rest_framework.permissions import IsAuthenticated
from rest_framework.authtoken.models import Token
from rest_framework.decorators import api_view, permission_classes
from django.contrib.auth import authenticate
from .models import Usuario, IntegranteDeGrupo, Grupo, GastoCompartido
from .serializers import UsuarioRegistroSerializer, GrupoCrearSerializer, GastoCompartidoSerializer, ReporteSerializer
from decimal import Decimal
from django.db import transaction
from .distribution import distribute

# === Métodos del modelo ===
class LoginView(APIView):
    def post(self, request):
        username = request.data.get("username")
        password = request.data.get("password")
        user = authenticate(username=username, password=password)
        if user:
            token, _ = Token.objects.get_or_create(user=user)
            return Response({"token": token.key})
        return Response({"error": "Credenciales inválidas"}, status=status.HTTP_401_UNAUTHORIZED)

class RegistroUsuarioView(generics.CreateAPIView):
    queryset = Usuario.objects.all()
    serializer_class = UsuarioRegistroSerializer

@api_view(['GET'])
@permission_classes([IsAuthenticated])
def perfil_usuario(request):
    user = request.user
    return Response({
        "id": user.id,
        "username": user.username,
        "is_admin": user.is_admin
    })

@api_view(['GET'])
@permission_classes([IsAuthenticated])
def grupos_del_usuario(request):
    usuario = request.user
    integrantes = IntegranteDeGrupo.objects.filter(usuario=usuario).select_related('grupo')
    grupos = [
        {
            "id": i.grupo.id,
            "nombre": i.grupo.nombre,
            "es_jefe": i.grupo.jefe == usuario,
            "ingreso_personal": float(i.ingreso_personal),
            "porcentaje": float(i.porcentaje),
        }
        for i in integrantes
    ]
    return Response(grupos)

@api_view(['POST'])
@permission_classes([IsAuthenticated])
@transaction.atomic
def crear_grupo(request):
    serializer = GrupoCrearSerializer(data=request.data)
    if serializer.is_valid():
        ingreso = serializer.validated_data['ingreso_personal']
        grupo = Grupo.objects.create(
            nombre=serializer.validated_data['nombre'],
            jefe=request.user
        )
        # Asegurar creación manual del jefe como integrante con ingreso recibido
        IntegranteDeGrupo.objects.get_or_create(
            usuario=request.user,
            grupo=grupo,
            defaults={'ingreso_personal': ingreso, 'porcentaje': 0}
        )
        # Crear gasto inicial con monto 0 y método vacío
        GastoCompartido.objects.create(
            grupo=grupo,
            monto_total=Decimal('0'),
            metodo_distribucion='',
            creado_por=request.user
        )
        return Response({
            "id": grupo.id,
            "nombre": grupo.nombre,
            "jefe": grupo.jefe.username
        }, status=status.HTTP_201_CREATED)
    return Response(serializer.errors, status=status.HTTP_400_BAD_REQUEST)

@api_view(['PATCH'])
@permission_classes([IsAuthenticated])
@transaction.atomic
def modificar_gasto(request, grupo_id):
    grupo = Grupo.objects.filter(id=grupo_id).first()
    if not grupo:
        return Response({'error': 'Grupo no encontrado'}, status=404)
    if grupo.jefe != request.user:
        return Response({'error': 'Solo el jefe puede modificar gastos'}, status=403)
    gasto = grupo.gastos.order_by('-fecha_creacion', '-id').first()
    if not gasto:
        return Response({'error': 'No hay gasto'}, status=404)
    gasto.monto_total = GastoCompartidoSerializer().fields['monto_total'].run_validation(request.data.get('monto_total'))
    gasto.save(update_fields=['monto_total'])
    if gasto.metodo_distribucion:
        percentages = {i.usuario.username: str(i.porcentaje) for i in grupo.integrantes.select_related('usuario')}
        distribute(grupo, gasto, gasto.metodo_distribucion, percentages)
    return Response({'mensaje': 'Gasto actualizado'})


@api_view(['POST'])
@permission_classes([IsAuthenticated])
@transaction.atomic
def distribuir_gasto(request, grupo_id):
    grupo = Grupo.objects.filter(id=grupo_id).first()
    if not grupo:
        return Response({'error': 'Grupo no encontrado'}, status=404)
    if grupo.jefe != request.user:
        return Response({'error': 'Solo el jefe puede distribuir gastos'}, status=403)
    gasto = grupo.gastos.order_by('-fecha_creacion', '-id').first()
    if not gasto:
        return Response({'error': 'No hay gasto'}, status=404)
    distribute(grupo, gasto, request.data.get('metodo_distribucion'), request.data.get('porcentajes'))
    return Response({'mensaje': 'Distribucion aplicada'})


@api_view(['POST'])
@permission_classes([IsAuthenticated])
@transaction.atomic
def crear_gasto(request):
    serializer = GastoCompartidoSerializer(data=request.data)
    serializer.is_valid(raise_exception=True)
    data = serializer.validated_data
    grupo = data['grupo']
    if grupo.jefe != request.user:
        return Response({'error': 'Solo el jefe puede crear gastos'}, status=403)
    percentages = data.pop('porcentajes', None)
    gasto = GastoCompartido.objects.create(creado_por=request.user, **data)
    distribute(grupo, gasto, gasto.metodo_distribucion, percentages)
    return Response({'id': gasto.id}, status=201)


@api_view(['GET'])
@permission_classes([IsAuthenticated])
def detalle_grupo(request, grupo_id):
    try:
        grupo = Grupo.objects.get(id=grupo_id)

        if not IntegranteDeGrupo.objects.filter(grupo=grupo, usuario=request.user).exists():
            return Response({"error": "No perteneces a este grupo"}, status=403)

        gasto = GastoCompartido.objects.filter(grupo=grupo).order_by('-fecha_creacion').first()
        integrantes = IntegranteDeGrupo.objects.filter(grupo=grupo).select_related('usuario')
        

        return Response({
            "id": grupo.id,
            "nombre": grupo.nombre,
            "jefe": grupo.jefe.username,
            "jefe_correo": grupo.jefe.correo,
            "jefe_sexo": grupo.jefe.sexo,
            "fecha_creacion": grupo.fecha_creacion,
            "es_jefe": grupo.jefe == request.user,
            "gasto": {
                "monto_total": gasto.monto_total,
                "metodo_distribucion": gasto.metodo_distribucion,
                "fecha_creacion": gasto.fecha_creacion,
                "creado_por": gasto.creado_por.username,
            } if gasto else None,
            "integrantes": [
                {
                    "username": i.usuario.username,
                    "ingreso_personal": float(i.ingreso_personal),
                    "porcentaje": float(i.porcentaje),
                    "monto_asignado": float(i.monto_asignado),
                    "es_actual": i.usuario == request.user
                }
                for i in integrantes
            ]
        })

    except Grupo.DoesNotExist:
        return Response({"error": "Grupo no encontrado"}, status=404)

@api_view(['POST'])
@permission_classes([IsAuthenticated])
@transaction.atomic
def agregar_integrante(request, grupo_id):
    try:
        grupo = Grupo.objects.get(id=grupo_id)
        if grupo.jefe != request.user:
            return Response({"error": "Solo el jefe puede agregar integrantes"}, status=403)

        username = request.data.get('username')
        ingreso = GrupoCrearSerializer().fields['ingreso_personal'].run_validation(request.data.get('ingreso_personal'))

        if not username or ingreso is None:
            return Response({"error": "Datos incompletos"}, status=400)

        usuario = Usuario.objects.filter(username=username).first()
        if not usuario:
            return Response({"error": "Usuario no encontrado"}, status=404)

        integrante, creado = IntegranteDeGrupo.objects.get_or_create(
            usuario=usuario,
            grupo=grupo,
            defaults={'ingreso_personal': ingreso, 'porcentaje': 0}
        )

        if not creado:
            return Response({"error": "Ya es integrante"}, status=400)

        gasto = grupo.gastos.order_by('-fecha_creacion').first()
        if gasto and gasto.metodo_distribucion in ('EQUITATIVO', 'PROPORCIONAL'):
            distribute(grupo, gasto, gasto.metodo_distribucion)

        return Response({"mensaje": f"{username} añadido correctamente"}, status=201)

    except Grupo.DoesNotExist:
        return Response({"error": "Grupo no encontrado"}, status=404)


@api_view(['POST'])
@permission_classes([IsAuthenticated])
@transaction.atomic
def eliminar_integrante(request, grupo_id):
    try:
        grupo = Grupo.objects.get(id=grupo_id)
        if grupo.jefe != request.user:
            return Response({"error": "Solo el jefe puede eliminar integrantes"}, status=403)

        username = request.data.get("username")
        if not username:
            return Response({"error": "Falta el nombre de usuario"}, status=400)

        usuario = Usuario.objects.filter(username=username).first()
        if not usuario:
            return Response({"error": "Usuario no encontrado"}, status=404)

        if usuario == grupo.jefe:
            return Response({"error": "No se puede eliminar al jefe del grupo"}, status=400)

        eliminado = IntegranteDeGrupo.objects.filter(grupo=grupo, usuario=usuario).delete()
        if eliminado[0] == 0:
            return Response({"error": "Ese usuario no es integrante"}, status=404)

        gasto = grupo.gastos.order_by('-fecha_creacion').first()
        if gasto and gasto.metodo_distribucion in ('EQUITATIVO', 'PROPORCIONAL'):
            distribute(grupo, gasto, gasto.metodo_distribucion)

        return Response({"mensaje": f"{username} eliminado del grupo"}, status=200)

    except Grupo.DoesNotExist:
        return Response({"error": "Grupo no encontrado"}, status=404)

@api_view(['DELETE'])
@permission_classes([IsAuthenticated])
def eliminar_grupo(request, grupo_id):
    try:
        grupo = Grupo.objects.get(id=grupo_id)
        if grupo.jefe != request.user:
            return Response({"error": "Solo el jefe puede eliminar el grupo"}, status=403)

        grupo.delete()
        return Response({"mensaje": "Grupo eliminado correctamente"}, status=200)

    except Grupo.DoesNotExist:
        return Response({"error": "Grupo no encontrado"}, status=404)
    
@api_view(['POST'])
@permission_classes([IsAuthenticated])
@transaction.atomic
def salir_de_grupo(request, grupo_id):
    try:
        grupo = Grupo.objects.get(id=grupo_id)
        if grupo.jefe == request.user:
            return Response({"error": "El jefe no puede salirse del grupo"}, status=400)

        eliminado = IntegranteDeGrupo.objects.filter(grupo=grupo, usuario=request.user).delete()
        if eliminado[0] == 0:
            return Response({"error": "No perteneces a este grupo"}, status=404)

        gasto = grupo.gastos.order_by('-fecha_creacion').first()
        if gasto and gasto.metodo_distribucion in ('EQUITATIVO', 'PROPORCIONAL'):
            distribute(grupo, gasto, gasto.metodo_distribucion)

        return Response({"mensaje": "Has salido del grupo"}, status=200)

    except Grupo.DoesNotExist:
        return Response({"error": "Grupo no encontrado"}, status=404)

@api_view(['POST'])
@permission_classes([IsAuthenticated])
def reportar_integrante(request, grupo_id):
    try:
        grupo = Grupo.objects.get(id=grupo_id)
    except Grupo.DoesNotExist:
        return Response({"error": "Grupo no encontrado"}, status=404)

    serializer = ReporteSerializer(data=request.data, context={'request': request, 'grupo': grupo})
    if serializer.is_valid():
        serializer.save()
        return Response({"mensaje": "Reporte enviado correctamente"}, status=201)
    return Response(serializer.errors, status=400)