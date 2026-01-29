-- ============================================================================
-- SCRIPT DE MIGRACIÓN: Sincronizar serenvoice-actual con SERENVOICE
-- Fecha: 2026-01-29
-- Descripción: Agrega tablas y columnas faltantes de SERENVOICE.sql
-- ============================================================================

USE serenvoice;

SET FOREIGN_KEY_CHECKS = 0;

-- ============================================================================
-- 1. TABLAS NUEVAS QUE FALTAN EN serenvoice-actual
-- ============================================================================

-- Tabla: analisis_participante_actividad
-- Propósito: Análisis de voz de participantes en actividades grupales
CREATE TABLE IF NOT EXISTS `analisis_participante_actividad` (
  `id_analisis` int NOT NULL AUTO_INCREMENT,
  `id_actividad` int NOT NULL COMMENT 'FK a actividades_grupo',
  `id_usuario` int NOT NULL COMMENT 'Participante que realizó el análisis',
  `id_audio` int DEFAULT NULL COMMENT 'Audio grabado',
  `nivel_estres` float DEFAULT NULL,
  `nivel_ansiedad` float DEFAULT NULL,
  `emocion_dominante` varchar(50) DEFAULT NULL,
  `fecha_analisis` datetime DEFAULT CURRENT_TIMESTAMP,
  `activo` tinyint(1) DEFAULT 1,
  PRIMARY KEY (`id_analisis`),
  KEY `idx_actividad` (`id_actividad`),
  KEY `idx_usuario` (`id_usuario`),
  KEY `fk_analisis_audio` (`id_audio`),
  CONSTRAINT `analisis_participante_actividad_ibfk_1` FOREIGN KEY (`id_actividad`) REFERENCES `actividades_grupo` (`id_actividad`) ON DELETE CASCADE,
  CONSTRAINT `analisis_participante_actividad_ibfk_2` FOREIGN KEY (`id_usuario`) REFERENCES `usuario` (`id_usuario`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Tabla: analisis_voz_actividad
-- Propósito: Resultado agregado de análisis de voz en actividades grupales
CREATE TABLE IF NOT EXISTS `analisis_voz_actividad` (
  `id_analisis` int NOT NULL AUTO_INCREMENT,
  `id_actividad` int NOT NULL COMMENT 'FK a actividades_grupo',
  `id_usuario` int NOT NULL COMMENT 'Usuario que generó el análisis grupal',
  `promedio_estres` float DEFAULT NULL,
  `promedio_ansiedad` float DEFAULT NULL,
  `emocion_predominante` varchar(50) DEFAULT NULL,
  `total_participantes` int DEFAULT 0,
  `fecha_generacion` datetime DEFAULT CURRENT_TIMESTAMP,
  `resumen_ia` text COMMENT 'Resumen generado por IA',
  `activo` tinyint(1) DEFAULT 1,
  PRIMARY KEY (`id_analisis`),
  KEY `idx_actividad` (`id_actividad`),
  KEY `idx_usuario` (`id_usuario`),
  CONSTRAINT `analisis_voz_actividad_ibfk_1` FOREIGN KEY (`id_actividad`) REFERENCES `actividades_grupo` (`id_actividad`) ON DELETE CASCADE,
  CONSTRAINT `analisis_voz_actividad_ibfk_2` FOREIGN KEY (`id_usuario`) REFERENCES `usuario` (`id_usuario`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Tabla: analisis_voz_participante
-- Propósito: Análisis individual en actividades de voz (versión alternativa)
CREATE TABLE IF NOT EXISTS `analisis_voz_participante` (
  `id_analisis` int NOT NULL AUTO_INCREMENT,
  `id_actividad` int NOT NULL COMMENT 'FK a actividades_grupo',
  `id_usuario` int NOT NULL COMMENT 'Participante',
  `id_audio` int DEFAULT NULL COMMENT 'Audio analizado',
  `nivel_estres` float DEFAULT NULL,
  `nivel_ansiedad` float DEFAULT NULL,
  `emocion_dominante` varchar(50) DEFAULT NULL,
  `fecha_analisis` datetime DEFAULT CURRENT_TIMESTAMP,
  `activo` tinyint(1) DEFAULT 1,
  PRIMARY KEY (`id_analisis`),
  KEY `idx_participante_actividad` (`id_actividad`,`id_usuario`),
  KEY `fk_analisis_audio` (`id_audio`),
  CONSTRAINT `fk_analisis_actividad` FOREIGN KEY (`id_actividad`) REFERENCES `actividades_grupo` (`id_actividad`) ON DELETE CASCADE,
  CONSTRAINT `fk_analisis_usuario` FOREIGN KEY (`id_usuario`) REFERENCES `usuario` (`id_usuario`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================================================
-- 2. STORED PROCEDURE: sp_crear_notificacion_alerta
-- ============================================================================
-- Nota: Este procedure es referenciado por trg_notificar_alerta_mejorado
-- Crearlo si no existe

DELIMITER $$

DROP PROCEDURE IF EXISTS `sp_crear_notificacion_alerta`$$

CREATE PROCEDURE `sp_crear_notificacion_alerta`(
  IN p_id_usuario INT,
  IN p_tipo_template VARCHAR(100),
  IN p_variables JSON,
  IN p_id_referencia INT,
  IN p_tipo_referencia VARCHAR(50)
)
BEGIN
  DECLARE v_titulo VARCHAR(200);
  DECLARE v_mensaje TEXT;
  DECLARE v_icono VARCHAR(50);
  DECLARE v_prioridad VARCHAR(20);
  
  -- Obtener plantilla
  SELECT titulo_template, mensaje_template, icono, prioridad_default
  INTO v_titulo, v_mensaje, v_icono, v_prioridad
  FROM plantillas_notificacion
  WHERE codigo = p_tipo_template AND activo = 1
  LIMIT 1;
  
  -- Si no existe plantilla, usar valores por defecto
  IF v_titulo IS NULL THEN
    SET v_titulo = JSON_UNQUOTE(JSON_EXTRACT(p_variables, '$.titulo_custom'));
    SET v_mensaje = JSON_UNQUOTE(JSON_EXTRACT(p_variables, '$.mensaje_custom'));
    SET v_icono = '⚠️';
    SET v_prioridad = 'alta';
  END IF;
  
  -- Reemplazar variables en el mensaje
  IF p_variables IS NOT NULL THEN
    SET v_mensaje = REPLACE(v_mensaje, '{{nombre_usuario}}', 
      COALESCE(JSON_UNQUOTE(JSON_EXTRACT(p_variables, '$.nombre_usuario')), ''));
    SET v_mensaje = REPLACE(v_mensaje, '{{nivel_estres}}', 
      COALESCE(JSON_UNQUOTE(JSON_EXTRACT(p_variables, '$.nivel_estres')), ''));
    SET v_mensaje = REPLACE(v_mensaje, '{{recursos_emergencia}}', 
      COALESCE(JSON_UNQUOTE(JSON_EXTRACT(p_variables, '$.recursos_emergencia')), ''));
  END IF;
  
  -- Insertar notificación
  INSERT INTO notificaciones (
    id_usuario, tipo_notificacion, titulo, mensaje, icono,
    id_referencia, tipo_referencia, prioridad
  ) VALUES (
    p_id_usuario, 'alerta_critica', v_titulo, v_mensaje, v_icono,
    p_id_referencia, p_tipo_referencia, v_prioridad
  );
END$$

DELIMITER ;

-- ============================================================================
-- 3. VERIFICAR Y AGREGAR PLANTILLAS DE NOTIFICACIÓN FALTANTES
-- ============================================================================

INSERT IGNORE INTO `plantillas_notificacion` 
  (`codigo`, `tipo_notificacion`, `titulo_template`, `mensaje_template`, `icono`, `prioridad_default`, `activo`) 
VALUES
  ('alerta_critica_usuario', 'alerta_critica', '⚠️ Alerta Crítica', '{{mensaje_custom}}', '🚨', 'urgente', 1),
  ('alerta_critica_facilitador', 'alerta_critica', '🚨 Alerta: Atención requerida', 'El usuario {{nombre_usuario}} {{apellido_usuario}} presenta niveles críticos (Estrés: {{nivel_estres}}%, Ansiedad: {{nivel_ansiedad}}%). Fecha: {{fecha_alerta}}', '🚨', 'urgente', 1),
  ('alerta_alta', 'alerta_critica', '⚠️ Alerta Alta', '{{mensaje_custom}}', '⚠️', 'alta', 1),
  ('alerta_alta_facilitador', 'alerta_critica', '⚠️ Alerta Alta: Seguimiento requerido', 'El usuario {{nombre_usuario}} {{apellido_usuario}} muestra niveles elevados (Estrés: {{nivel_estres}}%, Ansiedad: {{nivel_ansiedad}}%). Considera hacer seguimiento.', '⚠️', 'alta', 1),
  ('alerta_media', 'recomendacion', '💡 Recomendación', '{{mensaje_personalizado}}', '💡', 'media', 1);

-- ============================================================================
-- 4. ÍNDICES FALTANTES EN TABLAS EXISTENTES
-- ============================================================================

-- Índices adicionales para optimizar consultas en actividades_grupo
ALTER TABLE `actividades_grupo` 
  ADD INDEX IF NOT EXISTS `idx_grupo_activo` (`id_grupo`, `activo`);

-- Índices para analisis
ALTER TABLE `analisis` 
  ADD INDEX IF NOT EXISTS `idx_fecha_analisis` (`fecha_analisis`);

-- Índices para audio
ALTER TABLE `audio` 
  ADD INDEX IF NOT EXISTS `idx_fecha_grabacion` (`fecha_grabacion`);

-- Índices para notificaciones
ALTER TABLE `notificaciones` 
  ADD INDEX IF NOT EXISTS `idx_usuario_tipo` (`id_usuario`, `tipo_notificacion`);

-- ============================================================================
-- 5. AJUSTAR AUTO_INCREMENT (Opcional - solo si necesitas sincronizar IDs)
-- ============================================================================

-- Comentado por seguridad - descomentar solo si quieres sincronizar los contadores
-- ALTER TABLE `actividades_grupo` AUTO_INCREMENT = 11;
-- ALTER TABLE `analisis` AUTO_INCREMENT = 51;
-- ALTER TABLE `audio` AUTO_INCREMENT = 51;

-- ============================================================================
-- 6. VERIFICACIÓN DE INTEGRIDAD
-- ============================================================================

SET FOREIGN_KEY_CHECKS = 1;

-- Verificar que todas las tablas existen
SELECT 
  'Verificación completada' AS status,
  COUNT(*) AS tablas_totales
FROM information_schema.tables 
WHERE table_schema = 'serenvoice'
  AND table_name IN (
    'analisis_participante_actividad',
    'analisis_voz_actividad', 
    'analisis_voz_participante'
  );

-- ============================================================================
-- NOTAS DE MIGRACIÓN
-- ============================================================================
-- 
-- DIFERENCIAS PRINCIPALES ENTRE LOS ESQUEMAS:
-- 
-- serenvoice-actual.sql tiene:
-- ✓ Stored procedures: sp_aceptar_invitacion, sp_rechazar_invitacion
-- ✓ Trigger mejorado: trg_notificar_alerta_mejorado (con llamadas a sp_crear_notificacion_alerta)
-- ✓ Columna es_actividad_voz en actividades_grupo
-- ✓ Sistema completo de sesiones grupales (sesion_actividad_grupal, participacion_sesion_grupal)
-- ✓ Tabla resultado_grupal para análisis agregados
-- ✓ Sistema de invitaciones con triggers
-- ✓ Vistas (vista_alertas_activas, vista_grupos_estadisticas, etc.)
-- 
-- SERENVOICE.sql tiene:
-- ✓ Tablas adicionales de análisis de voz grupal (agregadas en este script)
-- ✓ Más datos históricos (50 análisis vs 7)
-- ✓ Estructura más simple de triggers
-- 
-- RECOMENDACIONES POST-MIGRACIÓN:
-- 1. Ejecutar este script en un entorno de pruebas primero
-- 2. Hacer backup completo antes de aplicar en producción
-- 3. Verificar que los stored procedures se llaman correctamente
-- 4. Probar las nuevas tablas con datos de prueba
-- 5. Considerar si necesitas migrar los datos históricos de SERENVOICE.sql
-- 
-- ============================================================================

SELECT '✅ Script de migración ejecutado correctamente' AS resultado;
