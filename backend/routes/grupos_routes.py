# backend/routes/grupos_routes.py
from flask import Blueprint, request, jsonify
import traceback
from flask_jwt_extended import jwt_required, get_jwt_identity
from models.grupo import Grupo
from models.grupo_miembro import GrupoMiembro
from models.actividad_grupo import ActividadGrupo, ParticipacionActividad
from models.usuario import Usuario
from models.rol_usuario import RolUsuario
from models.invitacion_grupo import InvitacionGrupo
from datetime import datetime

bp = Blueprint('grupos', __name__, url_prefix='/api/grupos')

# ============================================================
# GRUPOS - CRUD
# ============================================================

@bp.route('/publicos', methods=['GET'])
@jwt_required()
def get_public_groups():
    """Obtener todos los grupos públicos disponibles para unirse"""
    try:
        identity = get_jwt_identity()
        try:
            current_user_id = int(identity)
        except Exception:
            current_user_id = identity.get('id_usuario') if isinstance(identity, dict) else identity

        # Obtener los grupos públicos
        grupos_publicos = Grupo.get_public_groups(current_user_id)
        
        return jsonify({
            'success': True,
            'data': grupos_publicos
        }), 200
        
    except Exception as e:
        tb = traceback.format_exc()
        print("[GRUPOS] Error en get_public_groups:\n", tb)
        return jsonify({'success': False, 'error': str(e)}), 500


@bp.route('/', methods=['GET'])
@jwt_required()
def get_all_groups():
    """Obtener todos los grupos disponibles (públicos o donde el usuario es miembro)"""
    try:
        identity = get_jwt_identity()
        try:
            current_user_id = int(identity)
        except Exception:
            # Si por alguna razón el identity es un dict
            current_user_id = identity.get('id_usuario') if isinstance(identity, dict) else identity

        # Obtener los grupos del usuario
        grupos_usuario = GrupoMiembro.get_user_groups(current_user_id)
        print(f"[GRUPOS] get_all_groups - usuario={current_user_id} grupos_found={len(grupos_usuario) if grupos_usuario else 0}")
        return jsonify(grupos_usuario), 200
        
    except Exception as e:
        tb = traceback.format_exc()
        print("[GRUPOS] Error en get_all_groups:\n", tb)
        return jsonify({'error': str(e), 'trace': tb}), 500


@bp.route('/', methods=['POST'])
@jwt_required()
def create_group():
    """Crear un nuevo grupo"""
    try:
        data = request.get_json() or {}
        identity = get_jwt_identity()
        try:
            current_user_id = int(identity)
        except Exception:
            current_user_id = identity.get('id_usuario') if isinstance(identity, dict) else identity

        # Aceptar tanto 'nombre_grupo' como 'nombre' desde el frontend
        nombre = data.get('nombre_grupo') or data.get('nombre')
        descripcion = data.get('descripcion') or data.get('description')

        # Validaciones
        if not nombre:
            return jsonify({'error': 'El nombre del grupo es requerido'}), 400

        # Crear grupo
        id_grupo = Grupo.create(
            nombre_grupo=nombre,
            id_facilitador=current_user_id,
            descripcion=descripcion,
            tipo_grupo=data.get('tipo_grupo', 'apoyo'),
            privacidad=data.get('privacidad', 'privado'),
            max_participantes=data.get('max_participantes'),
            codigo_acceso=data.get('codigo_acceso')  # Pasar código si el usuario lo proporciona
        )
        
        # Si el método devolvió un dict con metadata, extraer el id
        created_id = None
        if isinstance(id_grupo, dict):
            created_id = id_grupo.get('last_id') or id_grupo.get('lastrowid') or id_grupo.get('lastInsertId')
        else:
            try:
                created_id = int(id_grupo)
            except Exception:
                created_id = id_grupo

        # Agregar al facilitador como miembro
        grupo = Grupo.get_by_id(created_id)
        GrupoMiembro.add_member(created_id, current_user_id, 'facilitador')

        return jsonify({
            'message': 'Grupo creado exitosamente',
            'id_grupo': created_id,
            'codigo_acceso': grupo.get('codigo_acceso') if grupo else None
        }), 201
        
    except Exception as e:
        tb = traceback.format_exc()
        print("[GRUPOS] Error en create_group:\n", tb)
        return jsonify({'error': str(e), 'trace': tb}), 500


@bp.route('/<int:id_grupo>', methods=['GET'])
@jwt_required()
def get_group(id_grupo):
    """Obtener información de un grupo"""
    try:
        grupo = Grupo.get_by_id(id_grupo)
        if not grupo:
            return jsonify({'error': 'Grupo no encontrado'}), 404
        
        # Verificar si el usuario es miembro
        identity = get_jwt_identity()
        try:
            current_user_id = int(identity)
        except Exception:
            current_user_id = identity.get('id_usuario') if isinstance(identity, dict) else identity

        miembro = GrupoMiembro.is_member(id_grupo, current_user_id)
        
        if not miembro and grupo['privacidad'] == 'privado':
            return jsonify({'error': 'No tienes acceso a este grupo'}), 403
        
        return jsonify(grupo), 200
        
    except Exception as e:
        return jsonify({'error': str(e)}), 500


@bp.route('/<int:id_grupo>', methods=['PUT'])
@jwt_required()
def update_group(id_grupo):
    """Actualizar información del grupo"""
    try:
        identity = get_jwt_identity()
        try:
            current_user_id = int(identity)
        except Exception:
            current_user_id = identity.get('id_usuario') if isinstance(identity, dict) else identity
        data = request.get_json()
        
        # Verificar que sea facilitador
        grupo = Grupo.get_by_id(id_grupo)
        if not grupo:
            return jsonify({'error': 'Grupo no encontrado'}), 404
        
        if grupo['id_facilitador'] != current_user_id:
            return jsonify({'error': 'Solo el facilitador puede actualizar el grupo'}), 403
        
        # Actualizar
        Grupo.update(id_grupo, **data)
        
        return jsonify({'message': 'Grupo actualizado exitosamente'}), 200
        
    except Exception as e:
        return jsonify({'error': str(e)}), 500


@bp.route('/<int:id_grupo>', methods=['DELETE'])
@jwt_required()
def delete_group(id_grupo):
    """Eliminar un grupo (soft delete)"""
    try:
        identity = get_jwt_identity()
        try:
            current_user_id = int(identity)
        except Exception:
            current_user_id = identity.get('id_usuario') if isinstance(identity, dict) else identity
        
        # Verificar que sea facilitador
        grupo = Grupo.get_by_id(id_grupo)
        if not grupo:
            return jsonify({'error': 'Grupo no encontrado'}), 404
        
        if grupo['id_facilitador'] != current_user_id:
            return jsonify({'error': 'Solo el facilitador puede eliminar el grupo'}), 403
        
        Grupo.delete(id_grupo)
        return jsonify({'message': 'Grupo eliminado exitosamente'}), 200
        
    except Exception as e:
        return jsonify({'error': str(e)}), 500


# ============================================================
# MIEMBROS - GESTIÓN
# ============================================================

@bp.route('/<int:id_grupo>/unirse', methods=['POST'])
@jwt_required()
def join_group_by_id(id_grupo):
    """Unirse a un grupo público por ID"""
    from models.notificacion import Notificacion
    try:
        identity = get_jwt_identity()
        try:
            current_user_id = int(identity)
        except Exception:
            current_user_id = identity.get('id_usuario') if isinstance(identity, dict) else identity
        
        grupo = Grupo.get_by_id(id_grupo)
        
        if not grupo:
            return jsonify({'success': False, 'message': 'Grupo no encontrado'}), 404
        
        # Verificar si el grupo es público o si se proporcionó código de acceso
        data = request.get_json() or {}
        codigo_acceso = data.get('codigo_acceso')
        
        if grupo.get('privacidad') != 'publico':
            if not codigo_acceso:
                return jsonify({'success': False, 'message': 'Este grupo requiere un código de acceso'}), 400
            if codigo_acceso != grupo.get('codigo_acceso'):
                return jsonify({'success': False, 'message': 'Código de acceso incorrecto'}), 403
        
        # Verificar si ya es miembro
        es_miembro = GrupoMiembro.is_member(id_grupo, current_user_id)
        if es_miembro:
            return jsonify({'success': False, 'message': 'Ya eres miembro de este grupo'}), 400
        
        # Verificar límite de participantes
        if not Grupo.verify_max_participantes(id_grupo):
            return jsonify({'success': False, 'message': 'El grupo ha alcanzado su límite de participantes'}), 400
        
        # Agregar miembro
        GrupoMiembro.add_member(id_grupo, current_user_id)
        
        # Notificar al facilitador/dueño cuando alguien se une a grupo público
        id_facilitador = grupo.get('id_facilitador')
        if id_facilitador and id_facilitador != current_user_id:
            # Obtener info del usuario que se unió
            usuario_nuevo = Usuario.get_by_id(current_user_id)
            nombre_usuario = 'Un usuario'
            if usuario_nuevo:
                nombre_usuario = f"{usuario_nuevo.get('nombre', '')} {usuario_nuevo.get('apellido', '')}".strip() or 'Un usuario'
            
            nombre_grupo = grupo.get('nombre_grupo') or grupo.get('nombre') or 'tu grupo'
            
            Notificacion.create(
                id_usuario=id_facilitador,
                tipo_notificacion='grupo',
                titulo='Nuevo miembro en tu grupo',
                mensaje=f'{nombre_usuario} se ha unido al grupo "{nombre_grupo}".',
                icono='fa-user-plus',
                url_accion=f'/grupos/{id_grupo}',
                id_referencia=id_grupo,
                tipo_referencia='grupo',
                prioridad='media'
            )
            
            # También notificar a co-facilitadores
            miembros = GrupoMiembro.get_group_members(id_grupo)
            for m in miembros:
                if m.get('rol_grupo') == 'co_facilitador' and m.get('id_usuario') != current_user_id:
                    Notificacion.create(
                        id_usuario=m.get('id_usuario'),
                        tipo_notificacion='grupo',
                        titulo='Nuevo miembro en el grupo',
                        mensaje=f'{nombre_usuario} se ha unido al grupo "{nombre_grupo}".',
                        icono='fa-user-plus',
                        url_accion=f'/grupos/{id_grupo}',
                        id_referencia=id_grupo,
                        tipo_referencia='grupo',
                        prioridad='baja'
                    )
        
        return jsonify({
            'success': True,
            'message': 'Te has unido al grupo exitosamente',
            'grupo': grupo
        }), 200
        
    except Exception as e:
        tb = traceback.format_exc()
        print("[GRUPOS] Error en join_group_by_id:\n", tb)
        return jsonify({'success': False, 'message': str(e)}), 500


@bp.route('/codigo/<codigo>', methods=['POST'])
@jwt_required()
def join_group(codigo):
    """Unirse a un grupo por código de acceso"""
    try:
        identity = get_jwt_identity()
        try:
            current_user_id = int(identity)
        except Exception:
            current_user_id = identity.get('id_usuario') if isinstance(identity, dict) else identity
        grupo = Grupo.get_by_codigo(codigo)
        
        if not grupo:
            return jsonify({'error': 'Código inválido'}), 404
        
        # Verificar si ya es miembro
        miembro = GrupoMiembro.is_member(grupo['id_grupo'], current_user_id)
        if miembro:
            return jsonify({'error': 'Ya eres miembro de este grupo'}), 400
        
        # Verificar límite de participantes
        if not Grupo.verify_max_participantes(grupo['id_grupo']):
            return jsonify({'error': 'El grupo ha alcanzado su límite de participantes'}), 400
        
        # Agregar miembro
        GrupoMiembro.add_member(grupo['id_grupo'], current_user_id)
        
        return jsonify({
            'message': 'Te has unido al grupo exitosamente',
            'grupo': grupo
        }), 200
        
    except Exception as e:
        return jsonify({'error': str(e)}), 500


@bp.route('/mis-grupos', methods=['GET'])
@jwt_required()
def get_my_groups():
    """Obtener grupos del usuario actual"""
    try:
        identity = get_jwt_identity()
        try:
            current_user_id = int(identity)
        except Exception:
            current_user_id = identity.get('id_usuario') if isinstance(identity, dict) else identity
        grupos = GrupoMiembro.get_user_groups(current_user_id)
        
        return jsonify(grupos), 200
        
    except Exception as e:
        return jsonify({'error': str(e)}), 500


@bp.route('/<int:id_grupo>/miembros', methods=['GET'])
@jwt_required()
def get_group_members(id_grupo):
    """Obtener miembros de un grupo con su estado de invitación"""
    try:
        identity = get_jwt_identity()
        try:
            current_user_id = int(identity)
        except Exception:
            current_user_id = identity.get('id_usuario') if isinstance(identity, dict) else identity

        # Verificar acceso: admin o miembro del grupo
        is_admin = RolUsuario.has_role(current_user_id, 'admin')
        miembro = GrupoMiembro.is_member(id_grupo, current_user_id)
        if not miembro and not is_admin:
            return jsonify({'error': 'No tienes acceso a este grupo'}), 403
        
        miembros = GrupoMiembro.get_group_members(id_grupo)
        
        # Si es facilitador/co_facilitador o admin, agregar invitaciones pendientes
        es_facilitador = miembro and miembro.get('rol_grupo') in ['facilitador', 'co_facilitador']
        if es_facilitador or is_admin:
            invitaciones = InvitacionGrupo.get_invitaciones_enviadas_grupo(id_grupo)
            # Marcar cada miembro con su estado de invitación
            for m in miembros:
                m['estado_invitacion'] = 'aceptada'  # Ya son miembros activos
            
            # Agregar invitaciones pendientes/rechazadas como pseudo-miembros
            for inv in invitaciones:
                if inv.get('estado') in ['pendiente', 'rechazada']:
                    miembros.append({
                        'id_usuario': inv.get('id_usuario_invitado'),
                        'nombre': inv.get('invitado_nombre'),
                        'apellido': inv.get('invitado_apellido'),
                        'correo': inv.get('invitado_correo'),
                        'foto_perfil': inv.get('invitado_foto'),
                        'rol_grupo': inv.get('rol_propuesto', 'participante'),
                        'estado': inv.get('estado'),
                        'estado_invitacion': inv.get('estado'),
                        'fecha_invitacion': inv.get('fecha_invitacion'),
                        'id_invitacion': inv.get('id_invitacion'),
                        'es_invitacion': True  # Flag para distinguir en frontend
                    })
        
        return jsonify(miembros), 200
        
    except Exception as e:
        tb = traceback.format_exc()
        print("[GRUPOS] Error en get_group_members:\n", tb)
        return jsonify({'error': str(e)}), 500


@bp.route('/<int:id_grupo>/miembros', methods=['POST'])
@jwt_required()
def add_group_member(id_grupo):
    """
    Invitar un usuario al grupo (envía invitación en lugar de agregar directamente).
    Acepta payload con 'usuario_id' o 'correo', y opcionalmente 'mensaje' y 'rol_propuesto'.
    """
    try:
        data = request.get_json() or {}
        identity = get_jwt_identity()
        try:
            current_user_id = int(identity)
        except Exception:
            current_user_id = identity.get('id_usuario') if isinstance(identity, dict) else identity

        # Verificar que el grupo existe
        grupo = Grupo.get_by_id(id_grupo)
        if not grupo:
            return jsonify({'error': 'Grupo no encontrado'}), 404

        # Verificar permisos: solo facilitador o co_facilitador pueden invitar
        miembro_actual = GrupoMiembro.is_member(id_grupo, current_user_id)
        if not miembro_actual or miembro_actual.get('rol_grupo') not in ['facilitador', 'co_facilitador']:
            return jsonify({'error': 'No tienes permiso para invitar miembros'}), 403

        usuario_id = data.get('usuario_id') or data.get('id')
        if not usuario_id and data.get('correo'):
            usuario = Usuario.get_by_email(data.get('correo'))
            if usuario:
                usuario_id = usuario.get('id_usuario') or usuario.get('id')

        if not usuario_id:
            return jsonify({'error': 'Se requiere usuario_id o correo del usuario existente'}), 400

        # Evitar invitar a alguien que ya es miembro
        if GrupoMiembro.is_member(id_grupo, usuario_id):
            return jsonify({'error': 'El usuario ya es miembro del grupo'}), 400

        # Verificar si ya tiene una invitación pendiente
        invitacion_existente = InvitacionGrupo.tiene_invitacion_pendiente(id_grupo, usuario_id)
        if invitacion_existente:
            return jsonify({'error': 'El usuario ya tiene una invitación pendiente para este grupo'}), 400

        # Crear la invitación
        mensaje = data.get('mensaje')
        rol_propuesto = data.get('rol_propuesto', 'participante')
        
        id_invitacion = InvitacionGrupo.crear_invitacion(
            id_grupo=id_grupo,
            id_usuario_invitado=usuario_id,
            id_usuario_invita=current_user_id,
            mensaje=mensaje,
            rol_propuesto=rol_propuesto
        )
        
        if not id_invitacion:
            return jsonify({'error': 'Error al crear la invitación'}), 500

        return jsonify({
            'success': True,
            'message': 'Invitación enviada exitosamente',
            'id_invitacion': id_invitacion
        }), 201

    except Exception as e:
        tb = traceback.format_exc()
        print('[GRUPOS] Error en add_group_member (invitar):\n', tb)
        return jsonify({'error': str(e), 'trace': tb}), 500


@bp.route('/<int:id_grupo>/miembros/<int:id_usuario>', methods=['PUT'])
@jwt_required()
def update_member_role(id_grupo, id_usuario):
    """Actualizar el rol de un miembro en el grupo"""
    try:
        data = request.get_json() or {}
        identity = get_jwt_identity()
        try:
            current_user_id = int(identity)
        except Exception:
            current_user_id = identity.get('id_usuario') if isinstance(identity, dict) else identity
        
        nuevo_rol = data.get('rol_grupo') or data.get('rol')
        if not nuevo_rol:
            return jsonify({'error': 'Se requiere el nuevo rol'}), 400
        
        roles_validos = ['facilitador', 'co_facilitador', 'participante', 'observador']
        if nuevo_rol not in roles_validos:
            return jsonify({'error': f'Rol inválido. Roles permitidos: {", ".join(roles_validos)}'}), 400
        
        grupo = Grupo.get_by_id(id_grupo)
        if not grupo:
            return jsonify({'error': 'Grupo no encontrado'}), 404
        
        is_admin = RolUsuario.has_role(current_user_id, 'admin')
        is_facilitator = grupo['id_facilitador'] == current_user_id
        
        if not (is_facilitator or is_admin):
            return jsonify({'error': 'No tienes permiso para cambiar roles'}), 403
        
        miembro = GrupoMiembro.is_member(id_grupo, id_usuario)
        if not miembro:
            return jsonify({'error': 'El usuario no es miembro del grupo'}), 404
        
        GrupoMiembro.update_rol(miembro['id_grupo_miembro'], nuevo_rol)
        return jsonify({'message': 'Rol actualizado exitosamente', 'nuevo_rol': nuevo_rol}), 200
        
    except Exception as e:
        tb = traceback.format_exc()
        print('[GRUPOS] Error en update_member_role:\n', tb)
        return jsonify({'error': str(e)}), 500


@bp.route('/<int:id_grupo>/miembros/<int:id_usuario>', methods=['DELETE'])
@jwt_required()
def remove_member(id_grupo, id_usuario):
    """Remover un miembro del grupo"""
    try:
        identity = get_jwt_identity()
        try:
            current_user_id = int(identity)
        except Exception:
            current_user_id = identity.get('id_usuario') if isinstance(identity, dict) else identity
        
        # Verificar que sea facilitador, admin o el mismo usuario
        grupo = Grupo.get_by_id(id_grupo)
        if not grupo:
            return jsonify({'error': 'Grupo no encontrado'}), 404
        
        is_admin = RolUsuario.has_role(current_user_id, 'admin')
        is_facilitator = grupo['id_facilitador'] == current_user_id
        is_self = current_user_id == id_usuario
        
        if not (is_facilitator or is_self or is_admin):
            return jsonify({'error': 'No tienes permiso para esta acción'}), 403
        
        GrupoMiembro.remove_member(id_grupo, id_usuario)
        return jsonify({'message': 'Miembro removido exitosamente'}), 200
        
    except Exception as e:
        return jsonify({'error': str(e)}), 500


@bp.route('/<int:id_grupo>/estadisticas', methods=['GET'])
@jwt_required()
def get_group_stats(id_grupo):
    """Obtener estadísticas del grupo usando vista optimizada"""
    try:
        identity = get_jwt_identity()
        try:
            current_user_id = int(identity)
        except Exception:
            current_user_id = identity.get('id_usuario') if isinstance(identity, dict) else identity

        # Verificar acceso
        miembro = GrupoMiembro.is_member(id_grupo, current_user_id)
        if not miembro:
            return jsonify({'error': 'No tienes acceso a este grupo'}), 403
        
        stats = Grupo.get_estadisticas(id_grupo)
        if not stats:
            return jsonify({'error': 'Grupo no encontrado'}), 404
        
        return jsonify(stats), 200
        
    except Exception as e:
        return jsonify({'error': str(e)}), 500


@bp.route('/estadisticas', methods=['GET'])
@jwt_required()
def get_global_group_stats():
    """Obtener lista de grupos con estadísticas para administración"""
    try:
        from database.connection import DatabaseConnection
        
        # Usar la vista que ya existe en la base de datos
        query = "SELECT * FROM vista_grupos_estadisticas ORDER BY fecha_creacion DESC"
        
        result = DatabaseConnection.execute_query(query)
        grupos = result if result else []
        
        return jsonify({'data': grupos}), 200
    except Exception as e:
        tb = traceback.format_exc()
        print('[GRUPOS] Error en get_global_group_stats:\n', tb)
        return jsonify({'error': str(e), 'trace': tb}), 500


# ============================================================
# ACTIVIDADES - CRUD
# ============================================================

@bp.route('/<int:id_grupo>/actividades', methods=['POST'])
@jwt_required()
def create_activity(id_grupo):
    """Crear una nueva actividad para el grupo"""
    try:
        identity = get_jwt_identity()
        try:
            current_user_id = int(identity)
        except Exception:
            current_user_id = identity.get('id_usuario') if isinstance(identity, dict) else identity
        data = request.get_json()
        
        print(f"[DEBUG] create_activity - id_grupo: {id_grupo}, user: {current_user_id}, data: {data}")
        
        # Verificar que sea miembro (facilitador o co-facilitador)
        miembro = GrupoMiembro.is_member(id_grupo, current_user_id)
        print(f"[DEBUG] create_activity - miembro: {miembro}")
        if not miembro or miembro['rol_grupo'] not in ['facilitador', 'co_facilitador']:
            return jsonify({'error': 'No tienes permiso para crear actividades'}), 403
        
        # Validaciones
        if not data.get('titulo'):
            return jsonify({'error': 'El título es requerido'}), 400
        
        # Parsear fechas - soportar múltiples formatos
        def parse_date_field(key):
            v = data.get(key)
            if not v or v == '' or v == 'undefined':
                return None
            try:
                # Formato YYYY-MM-DD HH:MM
                return datetime.strptime(v, '%Y-%m-%d %H:%M')
            except Exception:
                pass
            try:
                # Formato YYYY-MM-DD
                return datetime.strptime(v, '%Y-%m-%d')
            except Exception:
                pass
            try:
                # Formato ISO
                return datetime.fromisoformat(v.replace('Z', '+00:00'))
            except Exception:
                pass
            # Si no se puede parsear, retornar None
            print(f"[WARN] No se pudo parsear fecha '{v}'")
            return None

        # Aceptar fecha_programada o fecha_inicio como alias -> normalizamos a fecha_inicio
        fecha_inicio = parse_date_field('fecha_programada') or parse_date_field('fecha_inicio')
        fecha_fin = parse_date_field('fecha_fin')

        # Crear actividad
        print(f"[DEBUG] create_activity - Creando con: id_grupo={id_grupo}, id_creador={current_user_id}, titulo={data['titulo']}, tipo={data.get('tipo_actividad', 'tarea')}, fecha_inicio={fecha_inicio}, fecha_fin={fecha_fin}")
        id_actividad = ActividadGrupo.create(
            id_grupo=id_grupo,
            id_creador=current_user_id,
            titulo=data['titulo'],
            descripcion=data.get('descripcion'),
            tipo_actividad=data.get('tipo_actividad', 'tarea'),
            fecha_inicio=fecha_inicio,
            fecha_fin=fecha_fin
        )
        print(f"[DEBUG] create_activity - Resultado: {id_actividad}")
        
        return jsonify({
            'message': 'Actividad creada exitosamente',
            'id_actividad': id_actividad
        }), 201
        
    except Exception as e:
        import traceback
        tb = traceback.format_exc()
        print(f"[ERROR] create_activity: {str(e)}\n{tb}")
        return jsonify({'error': str(e)}), 500


@bp.route('/<int:id_grupo>/actividades', methods=['GET'])
@jwt_required()
def get_group_activities(id_grupo):
    """Obtener actividades de un grupo"""
    try:
        identity = get_jwt_identity()
        try:
            current_user_id = int(identity)
        except Exception:
            current_user_id = identity.get('id_usuario') if isinstance(identity, dict) else identity

        # Verificar acceso: admin o miembro del grupo
        is_admin = RolUsuario.has_role(current_user_id, 'admin')
        miembro = GrupoMiembro.is_member(id_grupo, current_user_id)
        if not miembro and not is_admin:
            return jsonify({'error': 'No tienes acceso a este grupo'}), 403
        
        completada = request.args.get('completada')
        if completada is not None:
            completada = completada.lower() == 'true'
        
        actividades = ActividadGrupo.get_by_grupo(id_grupo, completada)
        return jsonify(actividades), 200
        
    except Exception as e:
        return jsonify({'error': str(e)}), 500


@bp.route('/<int:id_grupo>/actividades/<int:id_actividad>', methods=['DELETE'])
@jwt_required()
def delete_activity_by_group(id_grupo, id_actividad):
    """Eliminar una actividad del grupo (ruta con id_grupo)"""
    try:
        identity = get_jwt_identity()
        try:
            current_user_id = int(identity)
        except Exception:
            current_user_id = identity.get('id_usuario') if isinstance(identity, dict) else identity
        
        # Verificar que la actividad existe y pertenece al grupo
        actividad = ActividadGrupo.get_by_id(id_actividad)
        if not actividad:
            return jsonify({'error': 'Actividad no encontrada'}), 404
        
        if actividad['id_grupo'] != id_grupo:
            return jsonify({'error': 'La actividad no pertenece a este grupo'}), 400
        
        # Verificar que sea facilitador del grupo o admin
        grupo = Grupo.get_by_id(id_grupo)
        if not grupo:
            return jsonify({'error': 'Grupo no encontrado'}), 404
        
        is_admin = RolUsuario.has_role(current_user_id, 'admin')
        if grupo['id_facilitador'] != current_user_id and not is_admin:
            return jsonify({'error': 'Solo el facilitador o admin puede eliminar actividades'}), 403
        
        ActividadGrupo.delete(id_actividad)
        return jsonify({'message': 'Actividad eliminada exitosamente'}), 200
        
    except Exception as e:
        return jsonify({'error': str(e)}), 500


@bp.route('/actividades/<int:id_actividad>', methods=['DELETE'])
@jwt_required()
def delete_activity(id_actividad):
    """Eliminar una actividad del grupo"""
    try:
        identity = get_jwt_identity()
        try:
            current_user_id = int(identity)
        except Exception:
            current_user_id = identity.get('id_usuario') if isinstance(identity, dict) else identity
        
        # Verificar que la actividad existe
        actividad = ActividadGrupo.get_by_id(id_actividad)
        if not actividad:
            return jsonify({'error': 'Actividad no encontrada'}), 404
        
        # Verificar que sea facilitador del grupo o admin
        grupo = Grupo.get_by_id(actividad['id_grupo'])
        if not grupo:
            return jsonify({'error': 'Grupo no encontrado'}), 404
        
        is_admin = RolUsuario.has_role(current_user_id, 'admin')
        if grupo['id_facilitador'] != current_user_id and not is_admin:
            return jsonify({'error': 'Solo el facilitador o admin puede eliminar actividades'}), 403
        
        ActividadGrupo.delete(id_actividad)
        return jsonify({'message': 'Actividad eliminada exitosamente'}), 200
        
    except Exception as e:
        return jsonify({'error': str(e)}), 500


@bp.route('/actividades/<int:id_actividad>', methods=['GET'])
@jwt_required()
def get_activity(id_actividad):
    """Obtener detalles de una actividad"""
    try:
        actividad = ActividadGrupo.get_by_id(id_actividad)
        if not actividad:
            return jsonify({'error': 'Actividad no encontrada'}), 404
        
        return jsonify(actividad), 200
        
    except Exception as e:
        return jsonify({'error': str(e)}), 500


@bp.route('/actividades/<int:id_actividad>/mi-participacion', methods=['GET'])
@jwt_required()
def get_my_participation(id_actividad):
    """Obtener mi participación en una actividad"""
    try:
        identity = get_jwt_identity()
        try:
            current_user_id = int(identity)
        except Exception:
            current_user_id = identity.get('id_usuario') if isinstance(identity, dict) else identity
        
        participacion = ParticipacionActividad.check_participation(id_actividad, current_user_id)
        
        if participacion:
            return jsonify({
                'participando': True,
                'participacion': participacion
            }), 200
        else:
            return jsonify({
                'participando': False,
                'participacion': None
            }), 200
        
    except Exception as e:
        return jsonify({'error': str(e)}), 500


@bp.route('/actividades/<int:id_actividad>/participar', methods=['POST'])
@jwt_required()
def participate_activity(id_actividad):
    """Registrar participación en una actividad"""
    try:
        identity = get_jwt_identity()
        try:
            current_user_id = int(identity)
        except Exception:
            current_user_id = identity.get('id_usuario') if isinstance(identity, dict) else identity
        data = request.get_json()
        
        # Verificar que la actividad existe
        actividad = ActividadGrupo.get_by_id(id_actividad)
        if not actividad:
            return jsonify({'error': 'Actividad no encontrada'}), 404
        
        # Verificar que sea miembro del grupo
        miembro = GrupoMiembro.is_member(actividad['id_grupo'], current_user_id)
        if not miembro:
            return jsonify({'error': 'No eres miembro de este grupo'}), 403
        
        # Verificar si ya participó
        participacion = ParticipacionActividad.get_user_participation(
            id_actividad, current_user_id
        )
        if participacion:
            return jsonify({'error': 'Ya estás registrado en esta actividad'}), 400
        
        # Registrar participación
        id_participacion = ParticipacionActividad.create(
            id_actividad=id_actividad,
            id_usuario=current_user_id,
            estado_emocional_antes=data.get('estado_emocional_antes'),
            notas_participante=data.get('notas')
        )
        
        return jsonify({
            'message': 'Participación registrada exitosamente',
            'id_participacion': id_participacion
        }), 201
        
    except Exception as e:
        return jsonify({'error': str(e)}), 500


@bp.route('/participacion/<int:id_participacion>/completar', methods=['PUT'])
@jwt_required()
def complete_participation(id_participacion):
    """Marcar participación como completada"""
    try:
        identity = get_jwt_identity()
        try:
            current_user_id = int(identity)
        except Exception:
            current_user_id = identity.get('id_usuario') if isinstance(identity, dict) else identity
        data = request.get_json()
        
        # Verificar que sea su participación
        participacion = ParticipacionActividad.get_by_id(id_participacion)
        if not participacion:
            return jsonify({'error': 'Participación no encontrada'}), 404
        
        if participacion['id_usuario'] != current_user_id:
            return jsonify({'error': 'No puedes modificar esta participación'}), 403
        
        # Marcar como completada
        ParticipacionActividad.mark_completed(
            id_participacion=id_participacion,
            estado_emocional_despues=data.get('estado_emocional_despues'),
            notas_participante=data.get('notas')
        )
        
        return jsonify({'message': 'Participación completada exitosamente'}), 200
        
    except Exception as e:
        return jsonify({'error': str(e)}), 500

# ============================================================
# INVITACIONES A GRUPOS
# ============================================================

@bp.route('/invitaciones', methods=['GET'])
@jwt_required()
def get_my_invitations():
    """Obtener invitaciones pendientes del usuario actual"""
    try:
        identity = get_jwt_identity()
        try:
            current_user_id = int(identity)
        except Exception:
            current_user_id = identity.get('id_usuario') if isinstance(identity, dict) else identity
        
        invitaciones = InvitacionGrupo.get_invitaciones_pendientes_usuario(current_user_id)
        count = InvitacionGrupo.contar_invitaciones_pendientes(current_user_id)
        
        return jsonify({
            'success': True,
            'data': invitaciones,
            'count': count
        }), 200
        
    except Exception as e:
        tb = traceback.format_exc()
        print('[GRUPOS] Error en get_my_invitations:\n', tb)
        return jsonify({'error': str(e)}), 500


@bp.route('/invitaciones/historial', methods=['GET'])
@jwt_required()
def get_invitation_history():
    """Obtener historial de invitaciones del usuario"""
    try:
        identity = get_jwt_identity()
        try:
            current_user_id = int(identity)
        except Exception:
            current_user_id = identity.get('id_usuario') if isinstance(identity, dict) else identity
        
        limit = request.args.get('limit', 50, type=int)
        historial = InvitacionGrupo.get_historial_usuario(current_user_id, limit)
        
        return jsonify({
            'success': True,
            'data': historial
        }), 200
        
    except Exception as e:
        return jsonify({'error': str(e)}), 500


@bp.route('/invitaciones/<int:id_invitacion>', methods=['GET'])
@jwt_required()
def get_invitation_detail(id_invitacion):
    """Obtener detalle de una invitación"""
    try:
        identity = get_jwt_identity()
        try:
            current_user_id = int(identity)
        except Exception:
            current_user_id = identity.get('id_usuario') if isinstance(identity, dict) else identity
        
        invitacion = InvitacionGrupo.get_by_id(id_invitacion)
        
        if not invitacion:
            return jsonify({'error': 'Invitación no encontrada'}), 404
        
        # Verificar que sea el invitado o el invitador
        if invitacion['id_usuario_invitado'] != current_user_id and invitacion['id_usuario_invita'] != current_user_id:
            return jsonify({'error': 'No tienes acceso a esta invitación'}), 403
        
        return jsonify({
            'success': True,
            'data': invitacion
        }), 200
        
    except Exception as e:
        return jsonify({'error': str(e)}), 500


@bp.route('/invitaciones/<int:id_invitacion>/aceptar', methods=['POST'])
@jwt_required()
def accept_invitation(id_invitacion):
    """Aceptar una invitación a un grupo"""
    try:
        identity = get_jwt_identity()
        try:
            current_user_id = int(identity)
        except Exception:
            current_user_id = identity.get('id_usuario') if isinstance(identity, dict) else identity
        
        # Verificar que la invitación existe y es para este usuario
        invitacion = InvitacionGrupo.get_by_id(id_invitacion)
        if not invitacion:
            return jsonify({'error': 'Invitación no encontrada'}), 404
        
        if invitacion['id_usuario_invitado'] != current_user_id:
            return jsonify({'error': 'Esta invitación no es para ti'}), 403
        
        if invitacion['estado'] != 'pendiente':
            return jsonify({'error': f'La invitación ya fue {invitacion["estado"]}'}), 400
        
        # Aceptar la invitación
        result = InvitacionGrupo.aceptar_invitacion(id_invitacion, current_user_id)
        
        if result['success']:
            return jsonify({
                'success': True,
                'message': '¡Te has unido al grupo exitosamente!',
                'id_grupo': invitacion['id_grupo']
            }), 200
        else:
            return jsonify({'error': result.get('error', 'Error al aceptar invitación')}), 400
        
    except Exception as e:
        tb = traceback.format_exc()
        print('[GRUPOS] Error en accept_invitation:\n', tb)
        return jsonify({'error': str(e)}), 500


@bp.route('/invitaciones/<int:id_invitacion>/rechazar', methods=['POST'])
@jwt_required()
def reject_invitation(id_invitacion):
    """Rechazar una invitación a un grupo"""
    try:
        identity = get_jwt_identity()
        try:
            current_user_id = int(identity)
        except Exception:
            current_user_id = identity.get('id_usuario') if isinstance(identity, dict) else identity
        
        # Verificar que la invitación existe y es para este usuario
        invitacion = InvitacionGrupo.get_by_id(id_invitacion)
        if not invitacion:
            return jsonify({'error': 'Invitación no encontrada'}), 404
        
        if invitacion['id_usuario_invitado'] != current_user_id:
            return jsonify({'error': 'Esta invitación no es para ti'}), 403
        
        if invitacion['estado'] != 'pendiente':
            return jsonify({'error': f'La invitación ya fue {invitacion["estado"]}'}), 400
        
        # Rechazar la invitación
        result = InvitacionGrupo.rechazar_invitacion(id_invitacion, current_user_id)
        
        if result['success']:
            return jsonify({
                'success': True,
                'message': 'Invitación rechazada'
            }), 200
        else:
            return jsonify({'error': result.get('error', 'Error al rechazar invitación')}), 400
        
    except Exception as e:
        tb = traceback.format_exc()
        print('[GRUPOS] Error en reject_invitation:\n', tb)
        return jsonify({'error': str(e)}), 500


@bp.route('/invitaciones/<int:id_invitacion>/cancelar', methods=['DELETE'])
@jwt_required()
def cancel_invitation(id_invitacion):
    """Cancelar una invitación enviada (solo invitador o facilitador)"""
    try:
        identity = get_jwt_identity()
        try:
            current_user_id = int(identity)
        except Exception:
            current_user_id = identity.get('id_usuario') if isinstance(identity, dict) else identity
        
        invitacion = InvitacionGrupo.get_by_id(id_invitacion)
        if not invitacion:
            return jsonify({'error': 'Invitación no encontrada'}), 404
        
        if invitacion['estado'] != 'pendiente':
            return jsonify({'error': f'La invitación ya fue {invitacion["estado"]}'}), 400
        
        success = InvitacionGrupo.cancelar_invitacion(id_invitacion, current_user_id)
        
        if success:
            return jsonify({
                'success': True,
                'message': 'Invitación cancelada'
            }), 200
        else:
            return jsonify({'error': 'No tienes permiso para cancelar esta invitación'}), 403
        
    except Exception as e:
        return jsonify({'error': str(e)}), 500


@bp.route('/<int:id_grupo>/invitaciones', methods=['GET'])
@jwt_required()
def get_group_invitations(id_grupo):
    """Obtener invitaciones enviadas por un grupo (solo facilitador)"""
    try:
        identity = get_jwt_identity()
        try:
            current_user_id = int(identity)
        except Exception:
            current_user_id = identity.get('id_usuario') if isinstance(identity, dict) else identity
        
        # Verificar permisos
        grupo = Grupo.get_by_id(id_grupo)
        if not grupo:
            return jsonify({'error': 'Grupo no encontrado'}), 404
        
        miembro = GrupoMiembro.is_member(id_grupo, current_user_id)
        if not miembro or miembro.get('rol_grupo') not in ['facilitador', 'co_facilitador']:
            return jsonify({'error': 'No tienes permiso para ver las invitaciones'}), 403
        
        estado = request.args.get('estado')  # pendiente, aceptada, rechazada, etc.
        invitaciones = InvitacionGrupo.get_invitaciones_enviadas_grupo(id_grupo, estado)
        
        return jsonify({
            'success': True,
            'data': invitaciones
        }), 200
        
    except Exception as e:
        return jsonify({'error': str(e)}), 500