-- phpMyAdmin SQL Dump
-- version 5.2.1
-- https://www.phpmyadmin.net/
--
-- Servidor: 127.0.0.1
-- Tiempo de generación: 27-01-2026 a las 07:22:41
-- Versión del servidor: 10.4.32-MariaDB
-- Versión de PHP: 8.0.30

SET SQL_MODE = "NO_AUTO_VALUE_ON_ZERO";
START TRANSACTION;
SET time_zone = "+00:00";


/*!40101 SET @OLD_CHARACTER_SET_CLIENT=@@CHARACTER_SET_CLIENT */;
/*!40101 SET @OLD_CHARACTER_SET_RESULTS=@@CHARACTER_SET_RESULTS */;
/*!40101 SET @OLD_COLLATION_CONNECTION=@@COLLATION_CONNECTION */;
/*!40101 SET NAMES utf8mb4 */;

--
-- Base de datos: `serenvoice`
--

DELIMITER $$
--
-- Procedimientos
--
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_aceptar_invitacion` (IN `p_id_invitacion` INT, IN `p_id_usuario` INT)   BEGIN
  DECLARE v_id_grupo INT;
  DECLARE v_rol VARCHAR(50);
  DECLARE v_estado VARCHAR(20);
  
  -- Obtener datos de la invitación
  SELECT id_grupo, rol_propuesto, estado 
  INTO v_id_grupo, v_rol, v_estado
  FROM invitaciones_grupo 
  WHERE id_invitacion = p_id_invitacion 
    AND id_usuario_invitado = p_id_usuario;
  
  -- Verificar que la invitación existe y está pendiente
  IF v_estado IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invitación no encontrada';
  ELSEIF v_estado != 'pendiente' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La invitación ya fue respondida';
  END IF;
  
  -- Verificar que no sea ya miembro
  IF EXISTS (SELECT 1 FROM grupo_miembros WHERE id_grupo = v_id_grupo AND id_usuario = p_id_usuario AND activo = 1) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Ya eres miembro de este grupo';
  END IF;
  
  -- Agregar como miembro
  INSERT INTO grupo_miembros (id_grupo, id_usuario, rol_grupo, activo, estado, fecha_ingreso)
  VALUES (v_id_grupo, p_id_usuario, v_rol, 1, 'activo', NOW());
  
  -- Actualizar estado de la invitación
  UPDATE invitaciones_grupo 
  SET estado = 'aceptada', fecha_respuesta = NOW()
  WHERE id_invitacion = p_id_invitacion;
  
  SELECT 'Invitación aceptada exitosamente' AS mensaje, v_id_grupo AS id_grupo;
  
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_rechazar_invitacion` (IN `p_id_invitacion` INT, IN `p_id_usuario` INT)   BEGIN
  DECLARE v_estado VARCHAR(20);
  
  -- Obtener estado actual
  SELECT estado INTO v_estado
  FROM invitaciones_grupo 
  WHERE id_invitacion = p_id_invitacion 
    AND id_usuario_invitado = p_id_usuario;
  
  -- Verificar que la invitación existe y está pendiente
  IF v_estado IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invitación no encontrada';
  ELSEIF v_estado != 'pendiente' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La invitación ya fue respondida';
  END IF;
  
  -- Actualizar estado
  UPDATE invitaciones_grupo 
  SET estado = 'rechazada', fecha_respuesta = NOW()
  WHERE id_invitacion = p_id_invitacion;
  
  SELECT 'Invitación rechazada' AS mensaje;
  
END$$

DELIMITER ;

-- --------------------------------------------------------

--
-- Estructura de tabla para la tabla `actividades_grupo`
--

CREATE TABLE `actividades_grupo` (
  `id_actividad` int(11) NOT NULL,
  `id_grupo` int(11) NOT NULL,
  `id_creador` int(11) NOT NULL,
  `titulo` varchar(200) NOT NULL,
  `descripcion` text DEFAULT NULL,
  `tipo_actividad` enum('juego_grupal','ejercicio_respiracion','meditacion_guiada','reflexion','tarea','otro') DEFAULT 'tarea',
  `fecha_inicio` date DEFAULT NULL,
  `fecha_fin` date DEFAULT NULL,
  `completada` tinyint(1) DEFAULT 0,
  `activo` tinyint(1) DEFAULT 1,
  `es_actividad_voz` tinyint(1) DEFAULT 0 COMMENT 'Indica si es actividad de análisis de voz grupal'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

--
-- Volcado de datos para la tabla `actividades_grupo`
--

INSERT INTO `actividades_grupo` (`id_actividad`, `id_grupo`, `id_creador`, `titulo`, `descripcion`, `tipo_actividad`, `fecha_inicio`, `fecha_fin`, `completada`, `activo`, `es_actividad_voz`) VALUES
(1, 1, 2, 'asdasd', 'dadasdsad', '', '2026-01-18', '2026-02-18', 0, 0, 0),
(2, 1, 2, 'asdasdasd', 'adasdadasd', '', '2026-01-23', '2026-01-24', 0, 0, 0),
(3, 1, 2, 'asdadada', 'dasdasdasdasd', '', '2026-01-23', '2026-01-24', 0, 0, 0),
(4, 1, 2, 'asdasdasd', 'asdasdasd', '', '2026-01-23', '2026-01-24', 0, 0, 0),
(5, 1, 2, 'aaaaaaaaaaaaaa', 'aaaaaaaaaaaaaa', 'ejercicio_respiracion', '2026-01-23', '2026-01-24', 0, 0, 0);

--
-- Disparadores `actividades_grupo`
--
DELIMITER $$
CREATE TRIGGER `trg_notificar_actividad_grupo` AFTER INSERT ON `actividades_grupo` FOR EACH ROW BEGIN
  
  INSERT INTO notificaciones (
    id_usuario, tipo_notificacion, titulo, mensaje, icono,
    url_accion, id_referencia, tipo_referencia, prioridad
  )
  SELECT 
    gm.id_usuario,
    'actividad_grupo',
    CONCAT('Nueva actividad: ', NEW.titulo),
    NEW.descripcion,
    '?',
    CONCAT('/grupos/', NEW.id_grupo, '/actividades/', NEW.id_actividad),
    NEW.id_actividad,
    'actividad',
    'media'
  FROM grupo_miembros gm
  WHERE gm.id_grupo = NEW.id_grupo 
    AND gm.estado = 'activo'
    AND gm.id_usuario != NEW.id_creador; 
END
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Estructura de tabla para la tabla `alerta_analisis`
--

CREATE TABLE `alerta_analisis` (
  `id_alerta` int(11) NOT NULL,
  `id_resultado` int(11) NOT NULL,
  `tipo_alerta` enum('baja','media','alta','critica') DEFAULT 'media',
  `tipo_recomendacion` enum('advertencia','critica','informativa') DEFAULT NULL,
  `titulo` varchar(200) NOT NULL,
  `descripcion` text NOT NULL,
  `contexto` text DEFAULT NULL,
  `fecha` date NOT NULL DEFAULT curdate(),
  `fecha_creacion` datetime NOT NULL DEFAULT current_timestamp(),
  `fecha_revision` datetime DEFAULT NULL,
  `activo` tinyint(1) DEFAULT 1,
  `estado_alerta` enum('pendiente','en_proceso','resuelta','escalada') DEFAULT 'pendiente',
  `fecha_resolucion` datetime DEFAULT NULL,
  `id_usuario_asignado` int(11) DEFAULT NULL,
  `tiempo_respuesta` int(11) DEFAULT NULL,
  `notas_resolucion` text DEFAULT NULL,
  `escalada_desde` int(11) DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

--
-- Disparadores `alerta_analisis`
--
DELIMITER $$
CREATE TRIGGER `trg_notificar_alerta_mejorado` AFTER INSERT ON `alerta_analisis` FOR EACH ROW BEGIN
  DECLARE v_id_usuario INT;
  DECLARE v_nombre_usuario VARCHAR(100);
  DECLARE v_apellido_usuario VARCHAR(100);
  DECLARE v_id_facilitador INT;
  DECLARE v_variables JSON;
  DECLARE v_recursos_emergencia TEXT;
  DECLARE v_recomendacion TEXT;
  DECLARE v_nivel_estres FLOAT;
  DECLARE v_nivel_ansiedad FLOAT;
  
  
  SELECT 
    u.id_usuario, u.nombre, u.apellido,
    ra.nivel_estres, ra.nivel_ansiedad
  INTO 
    v_id_usuario, v_nombre_usuario, v_apellido_usuario,
    v_nivel_estres, v_nivel_ansiedad
  FROM resultado_analisis ra
  JOIN analisis an ON ra.id_analisis = an.id_analisis
  JOIN audio au ON an.id_audio = au.id_audio
  JOIN usuario u ON au.id_usuario = u.id_usuario
  WHERE ra.id_resultado = NEW.id_resultado;
  
  
  SELECT u.id_usuario
  INTO v_id_facilitador
  FROM grupo_miembros gm
  JOIN grupos g ON gm.id_grupo = g.id_grupo
  JOIN usuario u ON g.id_facilitador = u.id_usuario
  WHERE gm.id_usuario = v_id_usuario
    AND gm.estado = 'activo'
    AND g.activo = 1
  ORDER BY gm.fecha_ingreso DESC
  LIMIT 1;
  
  
  IF NEW.tipo_alerta = 'critica' THEN
    SET v_recursos_emergencia = 'L├¡nea Nacional: 911 | Salud Mental 24/7: 171';
    SET v_recomendacion = 'Por favor, contacta inmediatamente con un profesional.';
  ELSEIF NEW.tipo_alerta = 'alta' THEN
    SET v_recursos_emergencia = 'Contacta con tu facilitador o l├¡nea de apoyo: 171';
    SET v_recomendacion = 'Te sugerimos ejercicios de respiraci├│n y contacto con tu grupo.';
  ELSE
    SET v_recursos_emergencia = '';
    SET v_recomendacion = 'Intenta: Meditaci├│n guiada o Jard├¡n Zen virtual.';
  END IF;
  
  
  SET v_variables = JSON_OBJECT(
    'nombre_usuario', v_nombre_usuario,
    'apellido_usuario', v_apellido_usuario,
    'nivel_estres', ROUND(v_nivel_estres, 1),
    'nivel_ansiedad', ROUND(v_nivel_ansiedad, 1),
    'recursos_emergencia', v_recursos_emergencia,
    'recomendacion', v_recomendacion,
    'fecha_alerta', DATE_FORMAT(NEW.fecha_creacion, '%d/%m/%Y %H:%i'),
    'id_alerta', NEW.id_alerta
  );
  
  
  
  
  
  IF NEW.tipo_alerta = 'critica' THEN
    
    CALL sp_crear_notificacion_alerta(
      v_id_usuario, 
      'alerta_critica_usuario',
      JSON_SET(v_variables, 
        '$.titulo_custom', NEW.titulo,
        '$.mensaje_custom', CONCAT(NEW.descripcion, ' ', v_recursos_emergencia)
      ),
      NEW.id_alerta, 
      'alerta'
    );
    
    
    IF v_id_facilitador IS NOT NULL THEN
      CALL sp_crear_notificacion_alerta(
        v_id_facilitador,
        'alerta_critica_facilitador',
        v_variables,
        NEW.id_alerta,
        'alerta'
      );
    END IF;
    
  ELSEIF NEW.tipo_alerta = 'alta' THEN
    CALL sp_crear_notificacion_alerta(
      v_id_usuario,
      'alerta_alta',
      JSON_SET(v_variables, 
        '$.titulo_custom', NEW.titulo,
        '$.mensaje_custom', CONCAT(NEW.descripcion, ' ', v_recursos_emergencia)
      ),
      NEW.id_alerta,
      'alerta'
    );
    
    
    IF v_id_facilitador IS NOT NULL THEN
      CALL sp_crear_notificacion_alerta(
        v_id_facilitador,
        'alerta_alta_facilitador',
        v_variables,
        NEW.id_alerta,
        'alerta'
      );
    END IF;
    
  ELSEIF NEW.tipo_alerta = 'media' THEN
    CALL sp_crear_notificacion_alerta(
      v_id_usuario,
      'alerta_media',
      JSON_SET(v_variables, '$.mensaje_personalizado', v_recomendacion),
      NEW.id_alerta,
      'alerta'
    );
  END IF;
  
  
  INSERT INTO historial_alerta (
    id_alerta, accion, detalles
  ) VALUES (
    NEW.id_alerta, 
    'creada',
    CONCAT('Alerta ', NEW.tipo_alerta, ' creada: ', NEW.titulo)
  );
  
END
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Estructura de tabla para la tabla `analisis`
--

CREATE TABLE `analisis` (
  `id_analisis` int(11) NOT NULL,
  `id_audio` int(11) NOT NULL,
  `modelo_usado` varchar(100) DEFAULT NULL,
  `fecha_analisis` date NOT NULL DEFAULT curdate(),
  `estado_analisis` enum('procesando','completado','error') DEFAULT 'procesando',
  `duracion_procesamiento` float DEFAULT NULL COMMENT 'En segundos',
  `eliminado` tinyint(1) DEFAULT 0,
  `activo` tinyint(1) DEFAULT 1
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

--
-- Volcado de datos para la tabla `analisis`
--

INSERT INTO `analisis` (`id_analisis`, `id_audio`, `modelo_usado`, `fecha_analisis`, `estado_analisis`, `duracion_procesamiento`, `eliminado`, `activo`) VALUES
(1, 1, 'modelo_v1.0', '2026-01-18', 'completado', NULL, 0, 1),
(2, 2, 'modelo_v1.0', '2026-01-18', 'completado', NULL, 0, 1),
(3, 3, 'modelo_v1.0', '2026-01-19', 'completado', NULL, 0, 1),
(4, 4, 'modelo_v1.0', '2026-01-19', 'completado', NULL, 0, 1),
(5, 5, 'modelo_v1.0', '2026-01-19', 'completado', NULL, 0, 1),
(6, 6, 'modelo_v1.0', '2026-01-19', 'completado', NULL, 0, 1),
(7, 7, 'modelo_v1.0', '2026-01-19', 'completado', NULL, 0, 1);

-- --------------------------------------------------------

--
-- Estructura de tabla para la tabla `audio`
--

CREATE TABLE `audio` (
  `id_audio` int(11) NOT NULL,
  `id_usuario` int(11) NOT NULL,
  `nombre_archivo` varchar(255) NOT NULL,
  `ruta_archivo` varchar(500) NOT NULL,
  `duracion` float DEFAULT NULL,
  `tamano_archivo` float DEFAULT NULL COMMENT 'En MB',
  `fecha_grabacion` datetime NOT NULL DEFAULT current_timestamp(),
  `nivel_estres` float DEFAULT NULL,
  `nivel_ansiedad` float DEFAULT NULL,
  `nivel_felicidad` float DEFAULT NULL,
  `nivel_tristeza` float DEFAULT NULL,
  `nivel_miedo` float DEFAULT NULL,
  `nivel_neutral` float DEFAULT NULL,
  `nivel_enojo` float DEFAULT NULL,
  `nivel_sorpresa` float DEFAULT NULL,
  `procesado_por_ia` tinyint(1) DEFAULT 0,
  `eliminado` tinyint(1) DEFAULT 0,
  `activo` tinyint(1) DEFAULT 1
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

--
-- Volcado de datos para la tabla `audio`
--

INSERT INTO `audio` (`id_audio`, `id_usuario`, `nombre_archivo`, `ruta_archivo`, `duracion`, `tamano_archivo`, `fecha_grabacion`, `nivel_estres`, `nivel_ansiedad`, `nivel_felicidad`, `nivel_tristeza`, `nivel_miedo`, `nivel_neutral`, `nivel_enojo`, `nivel_sorpresa`, `procesado_por_ia`, `eliminado`, `activo`) VALUES
(1, 2, '20260118_173723_304818_711a11_grabacion.wav', '20260118_173723_304818_711a11_grabacion.wav', 11, NULL, '2026-01-18 17:37:34', 43.68, 5.36, 9.1, 13.4, 3, 0, 72.8, 1.6, 1, 0, 1),
(2, 2, '20260118_181931_823523_e38246_grabacion.wav', '20260118_181931_823523_e38246_grabacion.wav', 19, NULL, '2026-01-18 18:19:46', 57.18, 1.04, 1.9, 2.6, 0.1, 0.1, 95.3, 0, 1, 0, 1),
(3, 2, '20260119_221413_547399_d5aca9_grabacion.wav', '20260119_221413_547399_d5aca9_grabacion.wav', 12, NULL, '2026-01-19 22:14:25', 0.12, 0.04, 0.4, 0.1, 0, 99, 0.2, 0.3, 1, 0, 1),
(4, 2, '20260119_221555_753513_ed5e5e_grabacion.wav', '20260119_221555_753513_ed5e5e_grabacion.wav', 10, NULL, '2026-01-19 22:15:57', 0, 0.08, 2.3, 0.2, 0, 97.4, 0, 0, 1, 0, 1),
(5, 2, '20260119_221635_737886_d72a91_grabacion.wav', '20260119_221635_737886_d72a91_grabacion.wav', 11, NULL, '2026-01-19 22:16:37', 8.88, 0.72, 1.9, 1.8, 0.3, 73.7, 0.1, 22.2, 1, 0, 1),
(6, 2, '20260119_221709_035279_8bc3e7_grabacion.wav', '20260119_221709_035279_8bc3e7_grabacion.wav', 12, NULL, '2026-01-19 22:17:10', 0.04, 0.44, 4, 1.1, 0.1, 94.7, 0, 0.1, 1, 0, 1),
(7, 2, '20260119_221731_740360_03caee_grabacion.wav', '20260119_221731_740360_03caee_grabacion.wav', 14, NULL, '2026-01-19 22:17:33', 29.32, 0.06, 24.9, 0.1, 0.1, 1.7, 0, 73.3, 1, 0, 1);

-- --------------------------------------------------------

--
-- Estructura de tabla para la tabla `auditoria_seguridad`
--

CREATE TABLE `auditoria_seguridad` (
  `id_auditoria` int(10) UNSIGNED NOT NULL,
  `tipo_evento` varchar(50) NOT NULL,
  `id_usuario` int(10) UNSIGNED DEFAULT NULL,
  `descripcion` varchar(255) DEFAULT NULL,
  `ip_address` varchar(45) DEFAULT NULL,
  `user_agent` varchar(500) DEFAULT NULL,
  `datos_adicionales` longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_bin DEFAULT NULL CHECK (json_valid(`datos_adicionales`)),
  `exitoso` tinyint(1) NOT NULL DEFAULT 1,
  `fecha_evento` datetime NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

--
-- Volcado de datos para la tabla `auditoria_seguridad`
--

INSERT INTO `auditoria_seguridad` (`id_auditoria`, `tipo_evento`, `id_usuario`, `descripcion`, `ip_address`, `user_agent`, `datos_adicionales`, `exitoso`, `fecha_evento`) VALUES
(1, 'LOGIN', 2, 'Inicio de sesión', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0', NULL, 1, '2026-01-16 02:09:49'),
(2, 'LOGIN', 2, 'Inicio de sesión', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0', NULL, 1, '2026-01-16 02:12:40'),
(3, 'LOGIN', 3, 'Inicio de sesión', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0', NULL, 1, '2026-01-16 02:41:48'),
(4, 'LOGIN', 3, 'Inicio de sesión', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0', NULL, 1, '2026-01-16 02:41:51'),
(5, 'LOGIN', 3, 'Inicio de sesión', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0', NULL, 1, '2026-01-16 02:41:58'),
(6, 'LOGIN', 3, 'Inicio de sesión', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0', NULL, 1, '2026-01-16 02:42:16'),
(7, 'LOGIN', 3, 'Inicio de sesión', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0', NULL, 1, '2026-01-16 02:42:29'),
(8, 'LOGIN', 3, 'Inicio de sesión', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0', NULL, 1, '2026-01-16 02:42:48'),
(9, 'LOGIN', 3, 'Inicio de sesión', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0', NULL, 1, '2026-01-16 02:44:26'),
(10, 'LOGIN', 3, 'Inicio de sesión', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0', NULL, 1, '2026-01-16 02:51:26'),
(11, 'LOGIN', 3, 'Inicio de sesión', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0', NULL, 1, '2026-01-16 02:51:34'),
(12, 'LOGIN', 2, 'Inicio de sesión', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0', NULL, 1, '2026-01-16 02:51:41'),
(13, 'LOGIN', 2, 'Inicio de sesión', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36 Edg/144.0.0.0', NULL, 1, '2026-01-18 16:30:35'),
(14, 'LOGIN', 2, 'Inicio de sesión', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36 Edg/144.0.0.0', NULL, 1, '2026-01-18 16:32:40'),
(15, 'LOGIN', 2, 'Inicio de sesión', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36 Edg/144.0.0.0', NULL, 1, '2026-01-18 16:33:06'),
(16, 'LOGIN', 2, 'Inicio de sesión', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36 Edg/144.0.0.0', NULL, 1, '2026-01-18 16:34:24'),
(17, 'LOGIN', 2, 'Inicio de sesión', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36 Edg/144.0.0.0', NULL, 1, '2026-01-18 17:01:32'),
(18, 'LOGIN', 2, 'Inicio de sesión', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36 Edg/144.0.0.0', NULL, 1, '2026-01-18 17:16:50'),
(19, 'LOGIN', 2, 'Inicio de sesión', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36 Edg/144.0.0.0', NULL, 1, '2026-01-18 17:35:48'),
(20, 'LOGIN', 2, 'Inicio de sesión', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36 Edg/144.0.0.0', NULL, 1, '2026-01-19 22:13:46'),
(21, 'LOGIN', 2, 'Inicio de sesión', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36 Edg/144.0.0.0', NULL, 1, '2026-01-22 23:41:22'),
(22, 'LOGIN', 2, 'Inicio de sesión', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36 Edg/144.0.0.0', NULL, 1, '2026-01-22 23:46:48'),
(23, 'LOGIN', 2, 'Inicio de sesión', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36 Edg/144.0.0.0', NULL, 1, '2026-01-23 15:15:25'),
(24, 'LOGIN', 2, 'Inicio de sesión', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36 Edg/144.0.0.0', NULL, 1, '2026-01-26 16:44:20'),
(25, 'LOGIN', 2, 'Inicio de sesión', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36 Edg/144.0.0.0', NULL, 1, '2026-01-26 17:01:55'),
(26, 'LOGIN_FALLIDO', NULL, 'Credenciales incorrectas', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36', NULL, 0, '2026-01-26 17:29:47'),
(27, 'LOGIN', 3, 'Inicio de sesión', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36', NULL, 1, '2026-01-26 17:29:55'),
(28, 'LOGIN', 3, 'Inicio de sesión', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36', NULL, 1, '2026-01-27 00:33:31'),
(29, 'LOGIN', 2, 'Inicio de sesión', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36 Edg/144.0.0.0', NULL, 1, '2026-01-27 00:33:39'),
(30, 'LOGIN', 3, 'Inicio de sesión', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36', NULL, 1, '2026-01-27 01:20:55');

-- --------------------------------------------------------

--
-- Estructura de tabla para la tabla `grupos`
--

CREATE TABLE `grupos` (
  `id_grupo` int(11) NOT NULL,
  `nombre_grupo` varchar(200) NOT NULL,
  `descripcion` text DEFAULT NULL,
  `codigo_acceso` varchar(20) NOT NULL,
  `id_facilitador` int(11) NOT NULL,
  `tipo_grupo` enum('terapia','apoyo','taller','empresa','educativo','familiar','otro') DEFAULT 'apoyo',
  `privacidad` enum('publico','privado','por_invitacion') DEFAULT 'privado',
  `max_participantes` int(11) DEFAULT NULL,
  `fecha_creacion` datetime NOT NULL DEFAULT current_timestamp(),
  `activo` tinyint(1) DEFAULT 1
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

--
-- Volcado de datos para la tabla `grupos`
--

INSERT INTO `grupos` (`id_grupo`, `nombre_grupo`, `descripcion`, `codigo_acceso`, `id_facilitador`, `tipo_grupo`, `privacidad`, `max_participantes`, `fecha_creacion`, `activo`) VALUES
(1, 'Grupo la Montañita', 'Nos vemos en la montaña', '908PGA9E', 2, 'apoyo', 'publico', 11, '2026-01-18 17:08:50', 1);

-- --------------------------------------------------------

--
-- Estructura de tabla para la tabla `grupo_miembros`
--

CREATE TABLE `grupo_miembros` (
  `id_grupo_miembro` int(11) NOT NULL,
  `id_grupo` int(11) NOT NULL,
  `id_usuario` int(11) NOT NULL,
  `rol_grupo` enum('facilitador','co_facilitador','participante','observador') DEFAULT 'participante',
  `fecha_ingreso` datetime NOT NULL DEFAULT current_timestamp(),
  `fecha_salida` datetime DEFAULT NULL,
  `estado` enum('activo','inactivo','suspendido') DEFAULT 'activo',
  `permisos_especiales` text DEFAULT NULL COMMENT 'JSON con permisos adicionales',
  `activo` tinyint(1) DEFAULT 1
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

--
-- Volcado de datos para la tabla `grupo_miembros`
--

INSERT INTO `grupo_miembros` (`id_grupo_miembro`, `id_grupo`, `id_usuario`, `rol_grupo`, `fecha_ingreso`, `fecha_salida`, `estado`, `permisos_especiales`, `activo`) VALUES
(2, 1, 2, 'facilitador', '2026-01-18 17:08:50', NULL, 'activo', NULL, 1),
(3, 1, 3, 'participante', '2026-01-26 17:03:21', '2026-01-27 01:04:58', 'inactivo', NULL, 0);

--
-- Disparadores `grupo_miembros`
--
DELIMITER $$
CREATE TRIGGER `trg_notificar_invitacion_grupo` AFTER INSERT ON `grupo_miembros` FOR EACH ROW BEGIN
  IF NEW.rol_grupo = 'participante' THEN
    INSERT INTO notificaciones (
      id_usuario, tipo_notificacion, titulo, mensaje, icono,
      url_accion, id_referencia, tipo_referencia, prioridad
    )
    SELECT 
      NEW.id_usuario,
      'invitacion_grupo',
      CONCAT('InvitaciÃ³n a ', g.nombre_grupo),
      CONCAT('Has sido invitado a unirte al grupo "', g.nombre_grupo, '"'),
      '?',
      CONCAT('/grupos/', NEW.id_grupo),
      NEW.id_grupo,
      'grupo',
      'alta'
    FROM grupos g
    WHERE g.id_grupo = NEW.id_grupo;
  END IF;
END
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Estructura de tabla para la tabla `historial_alerta`
--

CREATE TABLE `historial_alerta` (
  `id_historial` int(11) NOT NULL,
  `id_alerta` int(11) NOT NULL,
  `accion` enum('creada','asignada','contacto_exitoso','escalada','resuelta','archivada') DEFAULT NULL,
  `usuario_responsable` int(11) DEFAULT NULL,
  `detalles` text DEFAULT NULL,
  `fecha_accion` datetime DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Estructura de tabla para la tabla `invitaciones_grupo`
--

CREATE TABLE `invitaciones_grupo` (
  `id_invitacion` int(11) NOT NULL,
  `id_grupo` int(11) NOT NULL,
  `id_usuario_invitado` int(11) NOT NULL COMMENT 'Usuario que recibe la invitación',
  `id_usuario_invita` int(11) NOT NULL COMMENT 'Usuario que envía la invitación (facilitador/co-facilitador)',
  `estado` enum('pendiente','aceptada','rechazada','expirada','cancelada') DEFAULT 'pendiente',
  `mensaje` text DEFAULT NULL COMMENT 'Mensaje opcional del invitador',
  `rol_propuesto` varchar(50) DEFAULT 'participante' COMMENT 'Rol que tendrá si acepta',
  `fecha_invitacion` datetime DEFAULT current_timestamp(),
  `fecha_respuesta` datetime DEFAULT NULL,
  `fecha_expiracion` datetime DEFAULT NULL COMMENT 'Fecha límite para responder',
  `notificacion_enviada` tinyint(1) DEFAULT 0,
  `activo` tinyint(1) DEFAULT 1
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

--
-- Volcado de datos para la tabla `invitaciones_grupo`
--

INSERT INTO `invitaciones_grupo` (`id_invitacion`, `id_grupo`, `id_usuario_invitado`, `id_usuario_invita`, `estado`, `mensaje`, `rol_propuesto`, `fecha_invitacion`, `fecha_respuesta`, `fecha_expiracion`, `notificacion_enviada`, `activo`) VALUES
(2, 1, 3, 2, 'pendiente', NULL, 'participante', '2026-01-27 01:13:06', NULL, '2026-02-03 01:13:06', 0, 1);

--
-- Disparadores `invitaciones_grupo`
--
DELIMITER $$
CREATE TRIGGER `trg_notificar_nueva_invitacion` AFTER INSERT ON `invitaciones_grupo` FOR EACH ROW BEGIN
  DECLARE v_nombre_grupo VARCHAR(200);
  DECLARE v_nombre_invitador VARCHAR(200);
  
  SELECT nombre_grupo INTO v_nombre_grupo 
  FROM grupos WHERE id_grupo = NEW.id_grupo;
  
  SELECT CONCAT(nombre, ' ', COALESCE(apellido, '')) INTO v_nombre_invitador 
  FROM usuario WHERE id_usuario = NEW.id_usuario_invita;
  
  INSERT INTO notificaciones (
    id_usuario,
    tipo_notificacion,
    titulo,
    mensaje,
    icono,
    url_accion,
    id_referencia,
    tipo_referencia,
    prioridad
  ) VALUES (
    NEW.id_usuario_invitado,
    'invitacion_grupo',
    CONCAT('Invitacion a ', v_nombre_grupo),
    CONCAT(v_nombre_invitador, ' te ha invitado a unirte al grupo "', v_nombre_grupo, '". Revisa tu invitacion!'),
    '?',
    CONCAT('/invitaciones/', NEW.id_invitacion),
    NEW.id_invitacion,
    'invitacion',
    'alta'
  );
END
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Estructura de tabla para la tabla `juegos_terapeuticos`
--

CREATE TABLE `juegos_terapeuticos` (
  `id_juego` int(11) NOT NULL,
  `nombre` varchar(100) NOT NULL,
  `tipo_juego` varchar(20) NOT NULL,
  `descripcion` text DEFAULT NULL,
  `objetivo_emocional` varchar(20) DEFAULT NULL,
  `duracion_recomendada` int(11) DEFAULT NULL COMMENT 'DuraciÃ³n en minutos',
  `icono` varchar(10) DEFAULT NULL,
  `activo` tinyint(1) DEFAULT 1
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

--
-- Volcado de datos para la tabla `juegos_terapeuticos`
--

INSERT INTO `juegos_terapeuticos` (`id_juego`, `nombre`, `tipo_juego`, `descripcion`, `objetivo_emocional`, `duracion_recomendada`, `icono`, `activo`) VALUES
(1, 'Respiración Guiada', 'respiracion', 'Ejercicio guiado de respiración 4-4-6 para reducir la ansiedad y el estrés. Inhala, mantén y exhala siguiendo el ritmo visual.', 'ansiedad', 5, '🌬️', 1),
(2, 'Jardín Zen', 'mindfulness', 'Crea tu jardín zen virtual mientras practicas la atención plena. Planta flores, árboles y cuida tu espacio de paz interior.', 'estres', 10, '🌳', 1),
(3, 'Mandala Creativo', 'mandala', 'Colorea mandalas terapéuticos para relajarte y fomentar la creatividad. Elige colores y patrones para expresar tu estado emocional.', 'estres', 7, '🎨', 1),
(4, 'Puzzle Numérico', 'puzzle', 'Resuelve el puzzle deslizante 3x3 ordenando los números del 1 al 8. Ejercita tu mente mientras te concentras en el presente.', 'ansiedad', 8, '🧩', 1),
(5, 'Juego de Memoria', 'memoria', 'Encuentra los pares de emojis iguales ejercitando tu memoria. Un juego relajante que mejora la concentración y reduce el estrés.', 'estres', 15, '🃏', 1);

-- --------------------------------------------------------

--
-- Estructura de tabla para la tabla `notificaciones`
--

CREATE TABLE `notificaciones` (
  `id_notificacion` int(11) NOT NULL,
  `id_usuario` int(11) NOT NULL COMMENT 'Destinatario',
  `tipo_notificacion` enum('invitacion_grupo','actividad_grupo','recordatorio_actividad','recomendacion','alerta_critica','mensaje_facilitador','logro_desbloqueado','recordatorio_analisis','actualizacion_grupo','sistema') NOT NULL DEFAULT 'sistema',
  `titulo` varchar(200) NOT NULL,
  `mensaje` text NOT NULL,
  `icono` varchar(50) DEFAULT NULL COMMENT 'Emoji o clase CSS',
  `url_accion` varchar(500) DEFAULT NULL COMMENT 'URL a donde redirigir',
  `id_referencia` int(11) DEFAULT NULL COMMENT 'ID del objeto relacionado',
  `tipo_referencia` varchar(50) DEFAULT NULL COMMENT 'grupo, actividad, recomendacion, etc',
  `metadata` text DEFAULT NULL COMMENT 'JSON con datos adicionales',
  `leida` tinyint(1) DEFAULT 0,
  `fecha_leida` datetime DEFAULT NULL,
  `archivada` tinyint(1) DEFAULT 0,
  `fecha_archivado` datetime DEFAULT NULL,
  `prioridad` enum('baja','media','alta','urgente') DEFAULT 'media',
  `fecha_expiracion` datetime DEFAULT NULL COMMENT 'Para notificaciones temporales',
  `fecha_creacion` datetime NOT NULL DEFAULT current_timestamp(),
  `enviada_push` tinyint(1) DEFAULT 0 COMMENT 'Si se enviÃ³ push notification',
  `enviada_email` tinyint(1) DEFAULT 0 COMMENT 'Si se enviÃ³ por correo',
  `activo` tinyint(1) DEFAULT 1
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

--
-- Volcado de datos para la tabla `notificaciones`
--

INSERT INTO `notificaciones` (`id_notificacion`, `id_usuario`, `tipo_notificacion`, `titulo`, `mensaje`, `icono`, `url_accion`, `id_referencia`, `tipo_referencia`, `metadata`, `leida`, `fecha_leida`, `archivada`, `fecha_archivado`, `prioridad`, `fecha_expiracion`, `fecha_creacion`, `enviada_push`, `enviada_email`, `activo`) VALUES
(1, 2, 'recomendacion', 'Nueva recomendación personalizada', 'Realiza 3 series de 10 minutos de caminata rápida al aire libre para liberar tensiones', '?', '/recomendaciones/1', 1, 'recomendacion', NULL, 1, '2026-01-19 22:57:26', 0, NULL, 'media', NULL, '2026-01-18 17:37:34', 0, 0, 1),
(2, 2, 'recomendacion', 'Nueva recomendación personalizada', 'Practica técnicas de respiración diafragmática durante 7 minutos antes de acostarte', '?', '/recomendaciones/2', 2, 'recomendacion', NULL, 1, '2026-01-19 22:57:26', 0, NULL, 'media', NULL, '2026-01-18 17:37:34', 0, 0, 1),
(3, 2, 'recomendacion', 'Nueva recomendación personalizada', 'Realiza una visualización guiada enfocándote en un lugar tranquilo durante 12 minutos', '?', '/recomendaciones/3', 3, 'recomendacion', NULL, 1, '2026-01-19 22:57:26', 0, NULL, 'media', NULL, '2026-01-18 17:37:34', 0, 0, 1),
(4, 2, 'recomendacion', 'Nueva recomendación personalizada', 'Haz una secuencia de estiramientos suaves para el cuello y los hombros durante 8 minutos', '?', '/recomendaciones/4', 4, 'recomendacion', NULL, 1, '2026-01-19 22:57:26', 0, NULL, 'media', NULL, '2026-01-18 17:37:34', 0, 0, 1),
(5, 2, 'recomendacion', 'Nueva recomendaciÃ³n personalizada', 'Practica la técnica de respiración diafragmática durante 7 minutos, inspirando profundamente por la nariz y exhalando lentamente por la boca', '?', '/recomendaciones/5', 5, 'recomendacion', NULL, 1, '2026-01-19 22:57:26', 0, NULL, 'media', NULL, '2026-01-18 18:19:46', 0, 0, 1),
(6, 2, 'recomendacion', 'Nueva recomendaciÃ³n personalizada', 'Toma un descanso de 25 minutos para hacer un paseo corto alrededor de tu bloque de edificios y observa tus alrededor con atención', '?', '/recomendaciones/6', 6, 'recomendacion', NULL, 1, '2026-01-19 22:57:26', 0, NULL, 'media', NULL, '2026-01-18 18:19:46', 0, 0, 1),
(7, 2, 'recomendacion', 'Nueva recomendaciÃ³n personalizada', 'Medita visualizando un lugar tranquilo durante 12 minutos, enfocándote en los detalles sensoriales del lugar y permitiendo que tus pensamientos fluyan sin juzgar', '?', '/recomendaciones/7', 7, 'recomendacion', NULL, 1, '2026-01-19 22:57:26', 0, NULL, 'media', NULL, '2026-01-18 18:19:46', 0, 0, 1),
(8, 2, 'recomendacion', 'Nueva recomendaciÃ³n personalizada', 'Realiza 10 minutos de estiramientos dinámicos, moviéndote libremente y enfocándote en la liberación de tensión en tus músculos', '?', '/recomendaciones/8', 8, 'recomendacion', NULL, 1, '2026-01-19 22:57:26', 0, NULL, 'media', NULL, '2026-01-18 18:19:46', 0, 0, 1),
(9, 2, 'recomendacion', 'Nueva recomendaciÃ³n personalizada', 'Practica la respiración cíclica durante 7 minutos, inspirando por el núcleo de tu cuerpo y espirando por las puntas de tus dedos', '?', '/recomendaciones/9', 9, 'recomendacion', NULL, 1, '2026-01-19 22:57:26', 0, NULL, 'media', NULL, '2026-01-19 22:14:25', 0, 0, 1),
(10, 2, 'recomendacion', 'Nueva recomendaciÃ³n personalizada', 'Toma un descanso de 10 minutos para dibujar algo que te haga sonreír', '?', '/recomendaciones/10', 10, 'recomendacion', NULL, 1, '2026-01-19 22:57:26', 0, NULL, 'media', NULL, '2026-01-19 22:14:25', 0, 0, 1),
(11, 2, 'recomendacion', 'Nueva recomendaciÃ³n personalizada', 'Medita enfocándote en la respiración de tu pie izquierdo durante 8 minutos', '?', '/recomendaciones/11', 11, 'recomendacion', NULL, 1, '2026-01-19 22:57:26', 0, NULL, 'media', NULL, '2026-01-19 22:14:25', 0, 0, 1),
(12, 2, 'recomendacion', 'Nueva recomendaciÃ³n personalizada', 'Haz una caminata rápida de 15 minutos al aire libre en un entorno natural', '?', '/recomendaciones/12', 12, 'recomendacion', NULL, 1, '2026-01-19 22:57:26', 0, NULL, 'media', NULL, '2026-01-19 22:14:25', 0, 0, 1),
(13, 2, 'recomendacion', 'Nueva recomendaciÃ³n personalizada', 'Realiza una visualización de un lugar pacífico durante 12 minutos, imagina todos los detalles y sensaciones', '?', '/recomendaciones/13', 13, 'recomendacion', NULL, 1, '2026-01-19 22:57:26', 0, NULL, 'media', NULL, '2026-01-19 22:15:57', 0, 0, 1),
(14, 2, 'recomendacion', 'Nueva recomendaciÃ³n personalizada', 'Haz 20 minutos de caminata rápida al aire libre para mejorar tu estado de ánimo', '?', '/recomendaciones/14', 14, 'recomendacion', NULL, 1, '2026-01-19 22:57:26', 0, NULL, 'media', NULL, '2026-01-19 22:15:57', 0, 0, 1),
(15, 2, 'recomendacion', 'Nueva recomendaciÃ³n personalizada', 'Toma un descanso de 15 minutos para dibujar algo que te haga feliz', '?', '/recomendaciones/15', 15, 'recomendacion', NULL, 1, '2026-01-19 22:57:26', 0, NULL, 'media', NULL, '2026-01-19 22:15:57', 0, 0, 1),
(16, 2, 'recomendacion', 'Nueva recomendaciÃ³n personalizada', 'Practica la respiración diafragmática durante 6 minutos, enfócate en sentir la expansión del pecho', '?', '/recomendaciones/16', 16, 'recomendacion', NULL, 1, '2026-01-19 22:57:26', 0, NULL, 'media', NULL, '2026-01-19 22:15:57', 0, 0, 1),
(17, 2, 'recomendacion', 'Nueva recomendaciÃ³n personalizada', 'Practica visualización de un lugar tranquilo durante 15 minutos', '?', '/recomendaciones/17', 17, 'recomendacion', NULL, 1, '2026-01-19 22:57:26', 0, NULL, 'media', NULL, '2026-01-19 22:16:37', 0, 0, 1),
(18, 2, 'recomendacion', 'Nueva recomendaciÃ³n personalizada', 'Haz una caminata rápida de 20 minutos para liberar endorfinas', '?', '/recomendaciones/18', 18, 'recomendacion', NULL, 1, '2026-01-19 22:57:26', 0, NULL, 'media', NULL, '2026-01-19 22:16:37', 0, 0, 1),
(19, 2, 'recomendacion', 'Nueva recomendaciÃ³n personalizada', 'Realiza respiración diafragmática durante 7 minutos', '?', '/recomendaciones/19', 19, 'recomendacion', NULL, 1, '2026-01-19 22:57:26', 0, NULL, 'media', NULL, '2026-01-19 22:16:37', 0, 0, 1),
(20, 2, 'recomendacion', 'Nueva recomendaciÃ³n personalizada', 'Haz un conjunto de 10 ejercicios de estiramientos dinámicos de 3 minutos', '?', '/recomendaciones/20', 20, 'recomendacion', NULL, 1, '2026-01-19 22:57:26', 0, NULL, 'media', NULL, '2026-01-19 22:16:37', 0, 0, 1),
(21, 2, 'recomendacion', 'Nueva recomendaciÃ³n personalizada', 'Realiza 5 minutos de estiramientos lentos en la mañana para estimular tu circulación sanguínea', '?', '/recomendaciones/21', 21, 'recomendacion', NULL, 1, '2026-01-19 22:57:26', 0, NULL, 'media', NULL, '2026-01-19 22:17:10', 0, 0, 1),
(22, 2, 'recomendacion', 'Nueva recomendaciÃ³n personalizada', 'Practica la técnica de respiración diafragmática durante 8 minutos antes de acostarte', '?', '/recomendaciones/22', 22, 'recomendacion', NULL, 1, '2026-01-19 22:57:26', 0, NULL, 'media', NULL, '2026-01-19 22:17:10', 0, 0, 1),
(23, 2, 'recomendacion', 'Nueva recomendaciÃ³n personalizada', 'Realiza 10 minutos de meditación guiada enfocándote en la sensación de tu pie en el suelo', '?', '/recomendaciones/23', 23, 'recomendacion', NULL, 1, '2026-01-19 22:57:26', 0, NULL, 'media', NULL, '2026-01-19 22:17:10', 0, 0, 1),
(24, 2, 'recomendacion', 'Nueva recomendaciÃ³n personalizada', 'Haz 20 minutos de caminata rápida por la mañana para obtener una buena dosis de oxígeno y energía', '?', '/recomendaciones/24', 24, 'recomendacion', NULL, 1, '2026-01-19 22:57:26', 0, NULL, 'media', NULL, '2026-01-19 22:17:10', 0, 0, 1),
(25, 2, 'recomendacion', 'Nueva recomendaciÃ³n personalizada', 'Practica la técnica de respiración diafragmática durante 8 minutos, inspirando profundamente por la nariz y exhalando lentamente por la boca.', '?', '/recomendaciones/25', 25, 'recomendacion', NULL, 1, '2026-01-19 22:57:26', 0, NULL, 'media', NULL, '2026-01-19 22:17:33', 0, 0, 1),
(26, 2, 'recomendacion', 'Nueva recomendaciÃ³n personalizada', 'Realiza una meditación guiada de 12 minutos enfocándote en el presente y visualizando un lugar tranquilo y relajante.', '?', '/recomendaciones/26', 26, 'recomendacion', NULL, 1, '2026-01-19 22:57:26', 0, NULL, 'media', NULL, '2026-01-19 22:17:33', 0, 0, 1),
(27, 2, 'recomendacion', 'Nueva recomendaciÃ³n personalizada', 'Haz 20 minutos de caminata ligera al aire libre, disfrutando del paisaje y sintiendo la brisa en tu rostro.', '?', '/recomendaciones/27', 27, 'recomendacion', NULL, 1, '2026-01-19 22:57:26', 0, NULL, 'media', NULL, '2026-01-19 22:17:33', 0, 0, 1),
(28, 2, 'recomendacion', 'Nueva recomendaciÃ³n personalizada', 'Toma un descanso de 30 minutos y haz algo creativo, como dibujar o escribir un poema, sin preocuparte por la perfección.', '?', '/recomendaciones/28', 28, 'recomendacion', NULL, 1, '2026-01-19 22:57:26', 0, NULL, 'media', NULL, '2026-01-19 22:17:33', 0, 0, 1),
(29, 3, 'invitacion_grupo', 'InvitaciÃ³n a Grupo la Montañita', 'Has sido invitado a unirte al grupo \"Grupo la Montañita\"', '?', '/grupos/1', 1, 'grupo', NULL, 1, '2026-01-27 01:07:03', 0, NULL, 'alta', NULL, '2026-01-26 17:03:21', 0, 0, 1),
(31, 3, 'invitacion_grupo', 'Invitacion a Grupo la Montañita', 'Seren Voice te ha invitado a unirte al grupo \"Grupo la Montañita\". Revisa tu invitacion!', '📧', '/invitaciones/2', 2, 'invitacion', NULL, 1, '2026-01-27 01:20:35', 0, NULL, 'alta', NULL, '2026-01-27 01:13:06', 0, 0, 1);

-- --------------------------------------------------------

--
-- Estructura de tabla para la tabla `participacion_actividad`
--

CREATE TABLE `participacion_actividad` (
  `id_participacion` int(11) NOT NULL,
  `id_actividad` int(11) NOT NULL,
  `id_usuario` int(11) NOT NULL,
  `fecha_completada` datetime DEFAULT NULL,
  `notas_participante` text DEFAULT NULL,
  `estado_emocional_antes` varchar(50) DEFAULT NULL,
  `estado_emocional_despues` varchar(50) DEFAULT NULL,
  `completada` tinyint(1) DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

--
-- Volcado de datos para la tabla `participacion_actividad`
--

INSERT INTO `participacion_actividad` (`id_participacion`, `id_actividad`, `id_usuario`, `fecha_completada`, `notas_participante`, `estado_emocional_antes`, `estado_emocional_despues`, `completada`) VALUES
(1, 1, 2, NULL, NULL, NULL, NULL, 0),
(2, 2, 2, NULL, NULL, NULL, NULL, 0),
(3, 3, 2, NULL, NULL, NULL, NULL, 0),
(4, 5, 2, '2026-01-23 15:38:53', 'Ejercicio de respiración completado: 4 ciclos', NULL, 'relajado', 1);

-- --------------------------------------------------------

--
-- Estructura de tabla para la tabla `participacion_sesion_grupal`
--

CREATE TABLE `participacion_sesion_grupal` (
  `id_participacion` int(11) NOT NULL,
  `id_sesion` int(11) NOT NULL,
  `id_usuario` int(11) NOT NULL,
  `id_audio` int(11) DEFAULT NULL COMMENT 'Audio grabado por el participante',
  `id_analisis` int(11) DEFAULT NULL COMMENT 'Análisis del audio',
  `id_resultado` int(11) DEFAULT NULL COMMENT 'Resultado del análisis individual',
  `estado` enum('pendiente','grabando','analizando','completado','error') DEFAULT 'pendiente',
  `fecha_invitacion` datetime DEFAULT current_timestamp(),
  `fecha_completado` datetime DEFAULT NULL,
  `notificacion_enviada` tinyint(1) DEFAULT 0,
  `visto` tinyint(1) DEFAULT 0 COMMENT 'Si el usuario vio la invitación',
  `notas` text DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

--
-- Disparadores `participacion_sesion_grupal`
--
DELIMITER $$
CREATE TRIGGER `trg_actualizar_progreso_sesion` AFTER UPDATE ON `participacion_sesion_grupal` FOR EACH ROW BEGIN
  DECLARE v_completados INT;
  DECLARE v_total INT;
  
  -- Solo actuar si el estado cambió a 'completado'
  IF NEW.estado = 'completado' AND OLD.estado != 'completado' THEN
    
    -- Contar participantes completados
    SELECT COUNT(*) INTO v_completados
    FROM participacion_sesion_grupal
    WHERE id_sesion = NEW.id_sesion AND estado = 'completado';
    
    -- Obtener total de participantes
    SELECT total_participantes INTO v_total
    FROM sesion_actividad_grupal
    WHERE id_sesion = NEW.id_sesion;
    
    -- Actualizar contador en la sesión
    UPDATE sesion_actividad_grupal
    SET participantes_completados = v_completados
    WHERE id_sesion = NEW.id_sesion;
    
    -- Si todos completaron, marcar sesión como completada
    IF v_completados >= v_total AND v_total > 0 THEN
      UPDATE sesion_actividad_grupal
      SET estado = 'completada',
          fecha_completada = NOW()
      WHERE id_sesion = NEW.id_sesion;
    END IF;
  END IF;
END
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Estructura de tabla para la tabla `plantillas_notificacion`
--

CREATE TABLE `plantillas_notificacion` (
  `id_plantilla` int(11) NOT NULL,
  `codigo` varchar(100) NOT NULL COMMENT 'invitacion_grupo, nueva_recomendacion',
  `tipo_notificacion` enum('invitacion_grupo','actividad_grupo','recordatorio_actividad','recomendacion','alerta_critica','mensaje_facilitador','logro_desbloqueado','recordatorio_analisis','actualizacion_grupo','sistema') NOT NULL,
  `titulo_template` varchar(200) NOT NULL,
  `mensaje_template` text NOT NULL,
  `icono` varchar(50) DEFAULT NULL,
  `url_template` varchar(500) DEFAULT NULL,
  `prioridad_default` enum('baja','media','alta','urgente') DEFAULT 'media',
  `duracion_dias` int(11) DEFAULT NULL COMMENT 'DÃ­as antes de expirar',
  `enviar_email` tinyint(1) DEFAULT 0,
  `enviar_push` tinyint(1) DEFAULT 0,
  `activo` tinyint(1) DEFAULT 1,
  `fecha_creacion` datetime NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

--
-- Volcado de datos para la tabla `plantillas_notificacion`
--

INSERT INTO `plantillas_notificacion` (`id_plantilla`, `codigo`, `tipo_notificacion`, `titulo_template`, `mensaje_template`, `icono`, `url_template`, `prioridad_default`, `duracion_dias`, `enviar_email`, `enviar_push`, `activo`, `fecha_creacion`) VALUES
(1, 'invitacion_grupo', 'invitacion_grupo', 'Invitación a {{nombre_grupo}}', '{{nombre_facilitador}} te ha invitado a unirte al grupo \"{{nombre_grupo}}\". ¡Únete para participar en actividades terapéuticas!', '👥', '/grupos/invitacion/{{id_grupo}}', 'alta', NULL, 1, 1, 1, '2025-12-17 07:48:58'),
(2, 'nueva_actividad', 'actividad_grupo', 'Nueva actividad: {{titulo_actividad}}', 'Se ha creado una nueva actividad en {{nombre_grupo}}. Fecha: {{fecha_programada}}', '📋', '/grupos/{{id_grupo}}/actividades/{{id_actividad}}', 'media', NULL, 0, 1, 1, '2025-12-17 07:48:58'),
(3, 'recordatorio_actividad', 'recordatorio_actividad', 'Recordatorio: {{titulo_actividad}}', 'La actividad \"{{titulo_actividad}}\" está programada para {{fecha_programada}}. ¡No olvides participar!', '⏰', '/grupos/{{id_grupo}}/actividades/{{id_actividad}}', 'media', NULL, 0, 1, 1, '2025-12-17 07:48:58'),
(4, 'nueva_recomendacion', 'recomendacion', 'Nueva recomendación personalizada', 'Basado en tu último análisis, tenemos una recomendación de tipo {{tipo_recomendacion}} para ti.', '💡', '/recomendaciones/{{id_recomendacion}}', 'media', NULL, 1, 0, 1, '2025-12-17 07:48:58'),
(5, 'alerta_critica', 'alerta_critica', '⚠️ Alerta importante', '{{mensaje_alerta}}. Te recomendamos considerar apoyo profesional.', '🚨', '/alertas/{{id_alerta}}', 'urgente', NULL, 1, 1, 1, '2025-12-17 07:48:58'),
(6, 'logro_juego', 'logro_desbloqueado', '🎉 ¡Logro desbloqueado!', '¡Felicidades! Has completado {{nombre_logro}}. Sigue así.', '🏆', '/perfil/logros', 'baja', NULL, 0, 1, 1, '2025-12-17 07:48:58'),
(7, 'recordatorio_analisis', 'recordatorio_analisis', 'Es momento de registrar tu estado emocional', 'Han pasado {{dias}} días desde tu último análisis. ¿Cómo te sientes hoy?', '🎤', '/grabar', 'baja', NULL, 0, 1, 1, '2025-12-17 07:48:58'),
(8, 'mensaje_facilitador', 'mensaje_facilitador', 'Mensaje de {{nombre_facilitador}}', '{{mensaje}}', '💬', '/grupos/{{id_grupo}}/mensajes', 'media', NULL, 0, 1, 1, '2025-12-17 07:48:58'),
(9, 'sesion_grupal_iniciada', 'actividad_grupo', '🎤 Actividad Grupal: {{titulo}}', 'Se ha iniciado una actividad de análisis emocional en {{nombre_grupo}}. ¡Graba tu audio para participar!', '🎤', '/grupos/{{id_grupo}}/sesion/{{id_sesion}}', 'alta', NULL, 0, 1, 1, '2026-01-23 18:13:29'),
(10, 'sesion_grupal_completada', 'actividad_grupo', '✅ Actividad Completada: {{titulo}}', '¡Todos los miembros han completado la actividad! Ya puedes ver los resultados grupales.', '✅', '/grupos/{{id_grupo}}/sesion/{{id_sesion}}/resultados', 'alta', NULL, 0, 1, 1, '2026-01-23 18:13:29'),
(11, 'sesion_grupal_recordatorio', 'recordatorio_actividad', '⏰ Recordatorio: {{titulo}}', 'Aún no has grabado tu audio para la actividad grupal. ¡No te quedes fuera!', '⏰', '/grupos/{{id_grupo}}/sesion/{{id_sesion}}', 'media', NULL, 0, 1, 1, '2026-01-23 18:13:29');

-- --------------------------------------------------------

--
-- Estructura de tabla para la tabla `preferencias_notificacion`
--

CREATE TABLE `preferencias_notificacion` (
  `id_preferencia` int(11) NOT NULL,
  `id_usuario` int(11) NOT NULL,
  `invitacion_grupo_app` tinyint(1) DEFAULT 1,
  `invitacion_grupo_email` tinyint(1) DEFAULT 1,
  `invitacion_grupo_push` tinyint(1) DEFAULT 1,
  `actividad_grupo_app` tinyint(1) DEFAULT 1,
  `actividad_grupo_email` tinyint(1) DEFAULT 0,
  `actividad_grupo_push` tinyint(1) DEFAULT 1,
  `recomendacion_app` tinyint(1) DEFAULT 1,
  `recomendacion_email` tinyint(1) DEFAULT 1,
  `recomendacion_push` tinyint(1) DEFAULT 0,
  `alerta_critica_app` tinyint(1) DEFAULT 1,
  `alerta_critica_email` tinyint(1) DEFAULT 1,
  `alerta_critica_push` tinyint(1) DEFAULT 1,
  `recordatorio_app` tinyint(1) DEFAULT 1,
  `recordatorio_email` tinyint(1) DEFAULT 0,
  `recordatorio_push` tinyint(1) DEFAULT 1,
  `horario_inicio` time DEFAULT '08:00:00' COMMENT 'No molestar antes de',
  `horario_fin` time DEFAULT '22:00:00' COMMENT 'No molestar despuÃ©s de',
  `pausar_notificaciones` tinyint(1) DEFAULT 0,
  `fecha_pausa_hasta` datetime DEFAULT NULL,
  `fecha_creacion` datetime NOT NULL DEFAULT current_timestamp(),
  `fecha_modificacion` datetime DEFAULT NULL ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

--
-- Volcado de datos para la tabla `preferencias_notificacion`
--

INSERT INTO `preferencias_notificacion` (`id_preferencia`, `id_usuario`, `invitacion_grupo_app`, `invitacion_grupo_email`, `invitacion_grupo_push`, `actividad_grupo_app`, `actividad_grupo_email`, `actividad_grupo_push`, `recomendacion_app`, `recomendacion_email`, `recomendacion_push`, `alerta_critica_app`, `alerta_critica_email`, `alerta_critica_push`, `recordatorio_app`, `recordatorio_email`, `recordatorio_push`, `horario_inicio`, `horario_fin`, `pausar_notificaciones`, `fecha_pausa_hasta`, `fecha_creacion`, `fecha_modificacion`) VALUES
(1, 2, 1, 1, 1, 1, 0, 1, 1, 1, 0, 1, 1, 1, 1, 0, 1, '08:00:00', '22:00:00', 0, NULL, '2026-01-18 17:02:30', NULL);

-- --------------------------------------------------------

--
-- Estructura de tabla para la tabla `recomendaciones`
--

CREATE TABLE `recomendaciones` (
  `id_recomendacion` int(11) NOT NULL,
  `id_resultado` int(11) NOT NULL,
  `tipo_recomendacion` enum('respiracion','ejercicio','meditacion','profesional','pausa_activa','otros') DEFAULT NULL,
  `contenido` text NOT NULL,
  `prioridad` enum('baja','media','alta') DEFAULT 'media',
  `fecha_generacion` date NOT NULL DEFAULT curdate(),
  `aplica` tinyint(1) DEFAULT 0,
  `fecha_aplica` date DEFAULT NULL,
  `util` tinyint(1) DEFAULT NULL,
  `activo` tinyint(1) DEFAULT 1
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

--
-- Volcado de datos para la tabla `recomendaciones`
--

INSERT INTO `recomendaciones` (`id_recomendacion`, `id_resultado`, `tipo_recomendacion`, `contenido`, `prioridad`, `fecha_generacion`, `aplica`, `fecha_aplica`, `util`, `activo`) VALUES
(1, 1, 'pausa_activa', 'Realiza 3 series de 10 minutos de caminata rápida al aire libre para liberar tensiones', 'media', '2026-01-18', 0, NULL, NULL, 1),
(2, 1, 'respiracion', 'Practica técnicas de respiración diafragmática durante 7 minutos antes de acostarte', 'media', '2026-01-18', 0, NULL, NULL, 1),
(3, 1, 'meditacion', 'Realiza una visualización guiada enfocándote en un lugar tranquilo durante 12 minutos', 'media', '2026-01-18', 0, NULL, NULL, 1),
(4, 1, 'ejercicio', 'Haz una secuencia de estiramientos suaves para el cuello y los hombros durante 8 minutos', 'media', '2026-01-18', 0, NULL, NULL, 1),
(5, 2, 'respiracion', 'Practica la técnica de respiración diafragmática durante 7 minutos, inspirando profundamente por la nariz y exhalando lentamente por la boca', 'media', '2026-01-18', 0, NULL, NULL, 1),
(6, 2, 'pausa_activa', 'Toma un descanso de 25 minutos para hacer un paseo corto alrededor de tu bloque de edificios y observa tus alrededor con atención', 'media', '2026-01-18', 0, NULL, NULL, 1),
(7, 2, 'meditacion', 'Medita visualizando un lugar tranquilo durante 12 minutos, enfocándote en los detalles sensoriales del lugar y permitiendo que tus pensamientos fluyan sin juzgar', 'media', '2026-01-18', 0, NULL, NULL, 1),
(8, 2, 'ejercicio', 'Realiza 10 minutos de estiramientos dinámicos, moviéndote libremente y enfocándote en la liberación de tensión en tus músculos', 'media', '2026-01-18', 0, NULL, NULL, 1),
(9, 3, 'respiracion', 'Practica la respiración cíclica durante 7 minutos, inspirando por el núcleo de tu cuerpo y espirando por las puntas de tus dedos', 'media', '2026-01-19', 0, NULL, NULL, 1),
(10, 3, 'pausa_activa', 'Toma un descanso de 10 minutos para dibujar algo que te haga sonreír', 'media', '2026-01-19', 0, NULL, NULL, 1),
(11, 3, 'meditacion', 'Medita enfocándote en la respiración de tu pie izquierdo durante 8 minutos', 'media', '2026-01-19', 0, NULL, NULL, 1),
(12, 3, 'ejercicio', 'Haz una caminata rápida de 15 minutos al aire libre en un entorno natural', 'media', '2026-01-19', 0, NULL, NULL, 1),
(13, 4, 'meditacion', 'Realiza una visualización de un lugar pacífico durante 12 minutos, imagina todos los detalles y sensaciones', 'media', '2026-01-19', 0, NULL, NULL, 1),
(14, 4, 'ejercicio', 'Haz 20 minutos de caminata rápida al aire libre para mejorar tu estado de ánimo', 'media', '2026-01-19', 0, NULL, NULL, 1),
(15, 4, 'pausa_activa', 'Toma un descanso de 15 minutos para dibujar algo que te haga feliz', 'media', '2026-01-19', 0, NULL, NULL, 1),
(16, 4, 'respiracion', 'Practica la respiración diafragmática durante 6 minutos, enfócate en sentir la expansión del pecho', 'media', '2026-01-19', 0, NULL, NULL, 1),
(17, 5, 'meditacion', 'Practica visualización de un lugar tranquilo durante 15 minutos', 'media', '2026-01-19', 0, NULL, NULL, 1),
(18, 5, 'pausa_activa', 'Haz una caminata rápida de 20 minutos para liberar endorfinas', 'media', '2026-01-19', 0, NULL, NULL, 1),
(19, 5, 'respiracion', 'Realiza respiración diafragmática durante 7 minutos', 'media', '2026-01-19', 0, NULL, NULL, 1),
(20, 5, 'ejercicio', 'Haz un conjunto de 10 ejercicios de estiramientos dinámicos de 3 minutos', 'media', '2026-01-19', 0, NULL, NULL, 1),
(21, 6, 'pausa_activa', 'Realiza 5 minutos de estiramientos lentos en la mañana para estimular tu circulación sanguínea', 'media', '2026-01-19', 0, NULL, NULL, 1),
(22, 6, 'respiracion', 'Practica la técnica de respiración diafragmática durante 8 minutos antes de acostarte', 'media', '2026-01-19', 0, NULL, NULL, 1),
(23, 6, 'meditacion', 'Realiza 10 minutos de meditación guiada enfocándote en la sensación de tu pie en el suelo', 'media', '2026-01-19', 0, NULL, NULL, 1),
(24, 6, 'ejercicio', 'Haz 20 minutos de caminata rápida por la mañana para obtener una buena dosis de oxígeno y energía', 'media', '2026-01-19', 0, NULL, NULL, 1),
(25, 7, 'respiracion', 'Practica la técnica de respiración diafragmática durante 8 minutos, inspirando profundamente por la nariz y exhalando lentamente por la boca.', 'media', '2026-01-19', 0, NULL, NULL, 1),
(26, 7, 'meditacion', 'Realiza una meditación guiada de 12 minutos enfocándote en el presente y visualizando un lugar tranquilo y relajante.', 'media', '2026-01-19', 0, NULL, NULL, 1),
(27, 7, 'ejercicio', 'Haz 20 minutos de caminata ligera al aire libre, disfrutando del paisaje y sintiendo la brisa en tu rostro.', 'media', '2026-01-19', 0, NULL, NULL, 1),
(28, 7, 'pausa_activa', 'Toma un descanso de 30 minutos y haz algo creativo, como dibujar o escribir un poema, sin preocuparte por la perfección.', 'media', '2026-01-19', 0, NULL, NULL, 1);

--
-- Disparadores `recomendaciones`
--
DELIMITER $$
CREATE TRIGGER `trg_notificar_recomendacion` AFTER INSERT ON `recomendaciones` FOR EACH ROW BEGIN
  INSERT INTO notificaciones (
    id_usuario, tipo_notificacion, titulo, mensaje, icono,
    url_accion, id_referencia, tipo_referencia, prioridad
  )
  SELECT 
    au.id_usuario,
    'recomendacion',
    'Nueva recomendaciÃ³n personalizada',
    NEW.contenido,
    '?',
    CONCAT('/recomendaciones/', NEW.id_recomendacion),
    NEW.id_recomendacion,
    'recomendacion',
    NEW.prioridad
  FROM resultado_analisis ra
  JOIN analisis an ON ra.id_analisis = an.id_analisis
  JOIN audio au ON an.id_audio = au.id_audio
  WHERE ra.id_resultado = NEW.id_resultado;
END
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Estructura de tabla para la tabla `refresh_token`
--

CREATE TABLE `refresh_token` (
  `id_refresh_token` int(11) NOT NULL,
  `id_usuario` int(11) NOT NULL,
  `token_hash` varchar(255) NOT NULL,
  `dispositivo` varchar(100) DEFAULT NULL,
  `navegador` varchar(150) DEFAULT NULL,
  `sistema_operativo` varchar(100) DEFAULT NULL,
  `ip_address` varchar(45) DEFAULT NULL,
  `user_agent` text DEFAULT NULL,
  `fecha_creacion` datetime DEFAULT current_timestamp(),
  `fecha_expiracion` datetime NOT NULL,
  `es_recordarme` tinyint(1) DEFAULT 0,
  `activo` tinyint(1) DEFAULT 1,
  `revocado` tinyint(1) DEFAULT 0,
  `fecha_revocacion` datetime DEFAULT NULL,
  `ultimo_uso` datetime DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='Almacena refresh tokens para autenticación persistente';

--
-- Volcado de datos para la tabla `refresh_token`
--

INSERT INTO `refresh_token` (`id_refresh_token`, `id_usuario`, `token_hash`, `dispositivo`, `navegador`, `sistema_operativo`, `ip_address`, `user_agent`, `fecha_creacion`, `fecha_expiracion`, `es_recordarme`, `activo`, `revocado`, `fecha_revocacion`, `ultimo_uso`) VALUES
(1, 2, '9a4c2863ddb852a9c1a8ae64c7e7653d4b64484535833ca069bd66549201f30f', 'Desktop', 'Edge', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0', '2026-01-16 01:57:35', '2026-02-15 01:57:35', 1, 1, 0, NULL, NULL),
(2, 2, 'd4e5c517bee8bf91241aae25857b27ee864508d3954cdfcf37266bb4c76e88c0', 'Desktop', 'Edge', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0', '2026-01-16 02:00:02', '2026-01-23 02:00:02', 0, 1, 0, NULL, NULL),
(3, 2, '8ecf101ffef9df1250df4942ca5ddca7b1d6dcac855428d2e971702c67180e45', 'Desktop', 'Edge', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0', '2026-01-16 02:09:49', '2026-02-15 02:09:49', 1, 1, 0, NULL, NULL),
(4, 2, 'cbb9c1a7f888bd3e1247070a39610c2d5e89fe58a89706010a7e9b8ba556710e', 'Desktop', 'Edge', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0', '2026-01-16 02:12:40', '2026-01-23 02:12:40', 0, 1, 0, NULL, NULL),
(5, 3, '77dd24f356c4928a977cf5114410390fae05e2678e6c28cb052de416b03cc29e', 'Desktop', 'Edge', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0', '2026-01-16 02:41:48', '2026-01-23 02:41:48', 0, 1, 0, NULL, NULL),
(6, 3, 'ba175952eee4bfb527e530834c30c49a117cecad62dfa1d84a68ca496df1cef8', 'Desktop', 'Edge', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0', '2026-01-16 02:41:51', '2026-01-23 02:41:51', 0, 1, 0, NULL, NULL),
(7, 3, '667036c3ff6e3f5dc89d182098d7446501ac183b018eeaa6ef1f467a36dea209', 'Desktop', 'Edge', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0', '2026-01-16 02:41:58', '2026-01-23 02:41:58', 0, 1, 0, NULL, NULL),
(8, 3, '538518d9b702654faba3dfe49cd7a8d63247e778fc2dd0b4cac115fb1c403af6', 'Desktop', 'Edge', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0', '2026-01-16 02:42:16', '2026-01-23 02:42:16', 0, 1, 0, NULL, NULL),
(9, 3, '13387ce366a618e1e00452330a03aeed3a1c1a8fe892331e282eaa17a471c9b3', 'Desktop', 'Edge', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0', '2026-01-16 02:42:29', '2026-01-23 02:42:29', 0, 1, 0, NULL, NULL),
(10, 3, '94f970b6e1b5b08b1a1c64bf4dfa613e8dd2b1b7d08725c1e4bdd458731a8ea1', 'Desktop', 'Edge', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0', '2026-01-16 02:42:48', '2026-01-23 02:42:48', 0, 1, 0, NULL, NULL),
(11, 3, '305af138d86d4d086bd4082a74a75551d2f2eee05f403fbfb12de8868e20b0c0', 'Desktop', 'Edge', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0', '2026-01-16 02:44:26', '2026-01-23 02:44:26', 0, 1, 0, NULL, NULL),
(12, 3, 'f3cc897cb9b8e4a4b20b927990c4dbf554b74a11e8887095c0d8c84a266650cf', 'Desktop', 'Edge', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0', '2026-01-16 02:51:26', '2026-01-23 02:51:26', 0, 1, 0, NULL, NULL),
(13, 3, '248c7a8bd0d37ae6aba7a92344f438841a16b33fa2dc4f9825d62a4ff168bbab', 'Desktop', 'Edge', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0', '2026-01-16 02:51:34', '2026-01-23 02:51:34', 0, 1, 0, NULL, NULL),
(14, 2, '3969d60e63388b96ba07d7b01024f27953ce37aec7da5f7bd7d7d10687751582', 'Desktop', 'Edge', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0', '2026-01-16 02:51:41', '2026-01-23 02:51:41', 0, 1, 0, NULL, NULL),
(15, 2, '7da6952e16381f15ac6f2589e2f6388afa4966a2435f18810f7ce65fe971dc65', 'Desktop', 'Edge', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36 Edg/144.0.0.0', '2026-01-18 16:30:35', '2026-01-25 16:30:35', 0, 1, 0, NULL, NULL),
(16, 2, '3ebb7c502e84368791c9f84e1881fb73910d458e1469b59d2993b087f7f5715a', 'Desktop', 'Edge', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36 Edg/144.0.0.0', '2026-01-18 16:32:40', '2026-01-25 16:32:40', 0, 1, 0, NULL, NULL),
(17, 2, '2aa1947f5321c2a2e4927bb1614668432bae34abe546db02093b8cb7c899625c', 'Desktop', 'Edge', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36 Edg/144.0.0.0', '2026-01-18 16:33:06', '2026-01-25 16:33:06', 0, 1, 0, NULL, NULL),
(18, 2, 'd27e74197e64534daa11b901a0c4672dfb06f59cf14ef7a6170f78bd0b2a57c6', 'Desktop', 'Edge', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36 Edg/144.0.0.0', '2026-01-18 16:34:24', '2026-01-25 16:34:24', 0, 1, 0, NULL, NULL),
(19, 2, '4f587f809b5de316205a6dc7b5b37ac4f62c0d0aca50613c0f3174a2c5294446', 'Desktop', 'Edge', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36 Edg/144.0.0.0', '2026-01-18 17:01:32', '2026-01-25 17:01:32', 0, 1, 0, NULL, NULL),
(20, 2, '2f9512d61a27daa23eeb85e4387f73633c07c032061fbf7a209e26c940fb793f', 'Desktop', 'Edge', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36 Edg/144.0.0.0', '2026-01-18 17:16:50', '2026-01-25 17:16:50', 0, 1, 0, NULL, NULL),
(21, 2, '45e79b05535a4bd82cd60003824c787d9450ed204ad551402bdb49dc2cb9def2', 'Desktop', 'Edge', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36 Edg/144.0.0.0', '2026-01-18 17:35:48', '2026-01-25 17:35:48', 0, 1, 0, NULL, NULL),
(22, 2, '26f2f391c66f9700ffd57d8e99f03f25e002965c39ad235e457c790ea5adccab', 'Desktop', 'Edge', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36 Edg/144.0.0.0', '2026-01-19 22:13:46', '2026-01-26 22:13:46', 0, 1, 0, NULL, NULL),
(23, 2, 'e51fd8dc4cef64a0412080f12455e61d0a0e576e860add0dbd6434d1877380df', 'Desktop', 'Edge', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36 Edg/144.0.0.0', '2026-01-22 23:41:22', '2026-01-29 23:41:22', 0, 1, 0, NULL, NULL),
(24, 2, '27e2414125675eeef9c478ec9174ea4e3662ef8f4649bd24144d6a9b047eddc3', 'Desktop', 'Edge', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36 Edg/144.0.0.0', '2026-01-22 23:46:48', '2026-01-29 23:46:48', 0, 1, 0, NULL, NULL),
(25, 2, 'bef002413a16aeaedb7d1faa82fd8af04a2048a96c3d3d56a216a8225ea8e5e3', 'Desktop', 'Edge', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36 Edg/144.0.0.0', '2026-01-23 15:15:25', '2026-01-30 15:15:25', 0, 1, 0, NULL, NULL),
(26, 2, 'd9d9baa51cccb6851898f32ab2fa2bd562ca11ec59ede24d092569822b5e12de', 'Desktop', 'Edge', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36 Edg/144.0.0.0', '2026-01-26 16:44:20', '2026-02-02 16:44:20', 0, 1, 0, NULL, NULL),
(27, 2, 'f89a812f127fdc5a96b0adab67339a9f957f8205f04aba12bb3c89ecc5c7dbf0', 'Desktop', 'Edge', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36 Edg/144.0.0.0', '2026-01-26 17:01:55', '2026-02-02 17:01:55', 0, 1, 0, NULL, NULL),
(28, 3, 'cfed894d2c8dda1e967855e001497b6e58656e70efd130c1a6d1d36d57d63341', 'Desktop', 'Chrome', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36', '2026-01-26 17:29:55', '2026-02-02 17:29:55', 0, 1, 0, NULL, NULL),
(29, 3, '922a46c5d0b1ac0b18be814a25c24ec50e327fff4e3e7bdc66befd1e6bb4962e', 'Desktop', 'Chrome', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36', '2026-01-27 00:33:31', '2026-02-03 00:33:31', 0, 1, 0, NULL, NULL),
(30, 2, '98f1bc689e11c8c92b616b9ab0ff4736cc54af39aafed114e42243a0821b26aa', 'Desktop', 'Edge', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36 Edg/144.0.0.0', '2026-01-27 00:33:39', '2026-02-03 00:33:39', 0, 1, 0, NULL, NULL),
(31, 3, 'c0641b3d5eed410c79347add9c82b057fb11a8fef52084f32f3db0e1a16d7d5a', 'Desktop', 'Chrome', 'Windows', '127.0.0.1', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36', '2026-01-27 01:20:55', '2026-02-26 01:20:55', 1, 1, 0, NULL, NULL);

--
-- Disparadores `refresh_token`
--
DELIMITER $$
CREATE TRIGGER `before_refresh_token_update` BEFORE UPDATE ON `refresh_token` FOR EACH ROW BEGIN
    -- Actualizar último uso automáticamente
    IF NEW.activo = TRUE AND OLD.activo = TRUE THEN
        SET NEW.ultimo_uso = CURRENT_TIMESTAMP;
    END IF;
    
    -- Si se revoca, establecer fecha de revocación
    IF NEW.revocado = TRUE AND OLD.revocado = FALSE THEN
        SET NEW.fecha_revocacion = CURRENT_TIMESTAMP;
        SET NEW.activo = FALSE;
    END IF;
END
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Estructura de tabla para la tabla `reporte`
--

CREATE TABLE `reporte` (
  `id_reporte` int(11) NOT NULL,
  `id_usuario` int(11) NOT NULL,
  `titulo` varchar(200) NOT NULL,
  `descripcion` text DEFAULT NULL,
  `tipo_reporte` varchar(100) DEFAULT NULL,
  `fecha_creacion` date NOT NULL DEFAULT curdate(),
  `formato` enum('pdf','excel') DEFAULT 'pdf'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- --------------------------------------------------------

--
-- Estructura de tabla para la tabla `reporte_resultado`
--

CREATE TABLE `reporte_resultado` (
  `id_reporte_resultado` int(11) NOT NULL,
  `id_reporte` int(11) NOT NULL,
  `id_resultado` int(11) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- --------------------------------------------------------

--
-- Estructura de tabla para la tabla `resultado_analisis`
--

CREATE TABLE `resultado_analisis` (
  `id_resultado` int(11) NOT NULL,
  `id_analisis` int(11) NOT NULL,
  `nivel_estres` float NOT NULL,
  `nivel_ansiedad` float NOT NULL,
  `clasificacion` enum('normal','leve','moderado','alto','muy_alto') DEFAULT NULL,
  `confianza_modelo` float DEFAULT NULL,
  `emocion_dominante` varchar(50) DEFAULT NULL,
  `nivel_felicidad` float DEFAULT NULL,
  `nivel_tristeza` float DEFAULT NULL,
  `nivel_miedo` float DEFAULT NULL,
  `nivel_neutral` float DEFAULT NULL,
  `nivel_enojo` float DEFAULT NULL,
  `nivel_sorpresa` float DEFAULT NULL,
  `fecha_resultado` datetime NOT NULL DEFAULT current_timestamp(),
  `activo` tinyint(1) DEFAULT 1
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

--
-- Volcado de datos para la tabla `resultado_analisis`
--

INSERT INTO `resultado_analisis` (`id_resultado`, `id_analisis`, `nivel_estres`, `nivel_ansiedad`, `clasificacion`, `confianza_modelo`, `emocion_dominante`, `nivel_felicidad`, `nivel_tristeza`, `nivel_miedo`, `nivel_neutral`, `nivel_enojo`, `nivel_sorpresa`, `fecha_resultado`, `activo`) VALUES
(1, 1, 43.68, 5.36, 'leve', 72.79, 'Enojo', 9.1, 13.4, 3, 0, 72.8, 1.6, '2026-01-18 17:37:34', 1),
(2, 2, 57.18, 1.04, 'moderado', 95.27, 'Enojo', 1.9, 2.6, 0.1, 0.1, 95.3, 0, '2026-01-18 18:19:46', 1),
(3, 3, 0.12, 0.04, 'normal', 98.96, 'Neutral', 0.4, 0.1, 0, 99, 0.2, 0.3, '2026-01-19 22:14:25', 1),
(4, 4, 0, 0.08, 'normal', 97.4, 'Neutral', 2.3, 0.2, 0, 97.4, 0, 0, '2026-01-19 22:15:57', 1),
(5, 5, 8.88, 0.72, 'normal', 73.68, 'Neutral', 1.9, 1.8, 0.3, 73.7, 0.1, 22.2, '2026-01-19 22:16:37', 1),
(6, 6, 0.04, 0.44, 'normal', 94.67, 'Neutral', 4, 1.1, 0.1, 94.7, 0, 0.1, '2026-01-19 22:17:10', 1),
(7, 7, 29.32, 0.06, 'normal', 73.25, 'Sorpresa', 24.9, 0.1, 0.1, 1.7, 0, 73.3, '2026-01-19 22:17:33', 1);

-- --------------------------------------------------------

--
-- Estructura de tabla para la tabla `resultado_grupal`
--

CREATE TABLE `resultado_grupal` (
  `id_resultado_grupal` int(11) NOT NULL,
  `id_sesion` int(11) NOT NULL,
  `id_grupo` int(11) NOT NULL,
  `promedio_felicidad` float DEFAULT 0,
  `promedio_tristeza` float DEFAULT 0,
  `promedio_enojo` float DEFAULT 0,
  `promedio_miedo` float DEFAULT 0,
  `promedio_sorpresa` float DEFAULT 0,
  `promedio_neutral` float DEFAULT 0,
  `promedio_estres` float DEFAULT 0,
  `promedio_ansiedad` float DEFAULT 0,
  `emocion_predominante` varchar(50) DEFAULT NULL,
  `nivel_bienestar_grupal` float DEFAULT 0 COMMENT 'Índice de 0-100',
  `desviacion_estandar` float DEFAULT 0 COMMENT 'Variabilidad en el grupo',
  `confianza_promedio` float DEFAULT 0,
  `total_participantes` int(11) DEFAULT 0,
  `fecha_calculo` datetime DEFAULT current_timestamp(),
  `resumen_ia` text DEFAULT NULL COMMENT 'Análisis generado por IA',
  `recomendacion_grupal` text DEFAULT NULL,
  `activo` tinyint(1) DEFAULT 1
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- --------------------------------------------------------

--
-- Estructura de tabla para la tabla `rol`
--

CREATE TABLE `rol` (
  `id_rol` int(11) NOT NULL,
  `nombre_rol` varchar(50) NOT NULL,
  `descripcion` varchar(255) DEFAULT NULL,
  `activo` tinyint(1) DEFAULT 1
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

--
-- Volcado de datos para la tabla `rol`
--

INSERT INTO `rol` (`id_rol`, `nombre_rol`, `descripcion`, `activo`) VALUES
(1, 'Admin', 'Admin', 1),
(2, 'Usuario', 'Usuario', 1);

-- --------------------------------------------------------

--
-- Estructura de tabla para la tabla `rol_usuario`
--

CREATE TABLE `rol_usuario` (
  `id_rol_usuario` int(11) NOT NULL,
  `id_usuario` int(11) NOT NULL,
  `id_rol` int(11) NOT NULL,
  `fecha_creacion` datetime NOT NULL DEFAULT current_timestamp(),
  `fecha_modificacion` datetime DEFAULT NULL ON UPDATE current_timestamp(),
  `ultima_actualizacion` datetime DEFAULT NULL,
  `id_admin_asigna` int(11) DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

--
-- Volcado de datos para la tabla `rol_usuario`
--

INSERT INTO `rol_usuario` (`id_rol_usuario`, `id_usuario`, `id_rol`, `fecha_creacion`, `fecha_modificacion`, `ultima_actualizacion`, `id_admin_asigna`) VALUES
(1, 2, 2, '2026-01-16 01:56:41', NULL, NULL, NULL),
(2, 3, 2, '2026-01-16 02:40:01', NULL, NULL, NULL);

-- --------------------------------------------------------

--
-- Estructura de tabla para la tabla `sesion`
--

CREATE TABLE `sesion` (
  `id_sesion` int(11) NOT NULL,
  `id_usuario` int(11) NOT NULL,
  `fecha_inicio` datetime NOT NULL DEFAULT current_timestamp(),
  `fecha_fin` datetime DEFAULT NULL,
  `duracion` time DEFAULT NULL,
  `ip_address` varchar(45) DEFAULT NULL,
  `dispositivo` varchar(100) DEFAULT NULL,
  `navegador` varchar(100) DEFAULT NULL,
  `sistema_operativo` varchar(100) DEFAULT NULL,
  `ultimo_acceso` datetime DEFAULT NULL ON UPDATE current_timestamp(),
  `estado` enum('activa','cerrada') DEFAULT 'activa',
  `activo` tinyint(1) DEFAULT 1
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

--
-- Volcado de datos para la tabla `sesion`
--

INSERT INTO `sesion` (`id_sesion`, `id_usuario`, `fecha_inicio`, `fecha_fin`, `duracion`, `ip_address`, `dispositivo`, `navegador`, `sistema_operativo`, `ultimo_acceso`, `estado`, `activo`) VALUES
(1, 2, '2026-01-16 01:57:35', '2026-01-16 02:51:43', '00:54:08', '127.0.0.1', 'Desktop', 'Edge', 'Windows', '2026-01-16 02:51:43', 'cerrada', 1),
(2, 2, '2026-01-16 02:00:02', '2026-01-16 02:51:43', '00:51:41', '127.0.0.1', 'Desktop', 'Edge', 'Windows', '2026-01-16 02:51:43', 'cerrada', 1),
(3, 2, '2026-01-16 02:09:49', '2026-01-16 02:13:34', '00:03:45', '127.0.0.1', 'Desktop', 'Edge', 'Windows', '2026-01-16 02:13:34', 'cerrada', 1),
(4, 2, '2026-01-16 02:12:40', '2026-01-16 02:51:43', '00:39:03', '127.0.0.1', 'Desktop', 'Edge', 'Windows', '2026-01-16 02:51:43', 'cerrada', 1),
(5, 3, '2026-01-16 02:41:48', '2026-01-16 02:42:03', '00:00:15', '127.0.0.1', 'Desktop', 'Edge', 'Windows', '2026-01-16 02:42:03', 'cerrada', 1),
(6, 3, '2026-01-16 02:41:51', '2026-01-16 02:42:03', '00:00:12', '127.0.0.1', 'Desktop', 'Edge', 'Windows', '2026-01-16 02:42:03', 'cerrada', 1),
(7, 3, '2026-01-16 02:41:58', '2026-01-16 02:42:03', '00:00:05', '127.0.0.1', 'Desktop', 'Edge', 'Windows', '2026-01-16 02:42:03', 'cerrada', 1),
(8, 3, '2026-01-16 02:42:16', '2026-01-16 02:42:38', '00:00:22', '127.0.0.1', 'Desktop', 'Edge', 'Windows', '2026-01-16 02:42:38', 'cerrada', 1),
(9, 3, '2026-01-16 02:42:29', '2026-01-16 02:42:38', '00:00:09', '127.0.0.1', 'Desktop', 'Edge', 'Windows', '2026-01-16 02:42:38', 'cerrada', 1),
(10, 3, '2026-01-16 02:42:48', '2026-01-16 02:50:12', '00:07:24', '127.0.0.1', 'Desktop', 'Edge', 'Windows', '2026-01-16 02:50:12', 'cerrada', 1),
(11, 3, '2026-01-16 02:44:26', '2026-01-16 02:50:12', '00:05:46', '127.0.0.1', 'Desktop', 'Edge', 'Windows', '2026-01-16 02:50:12', 'cerrada', 1),
(12, 3, '2026-01-16 02:51:26', '2026-01-16 02:51:29', '00:00:03', '127.0.0.1', 'Desktop', 'Edge', 'Windows', '2026-01-16 02:51:29', 'cerrada', 1),
(13, 3, '2026-01-16 02:51:34', '2026-01-16 02:51:36', '00:00:02', '127.0.0.1', 'Desktop', 'Edge', 'Windows', '2026-01-16 02:51:36', 'cerrada', 1),
(14, 2, '2026-01-16 02:51:41', '2026-01-16 02:51:43', '00:00:02', '127.0.0.1', 'Desktop', 'Edge', 'Windows', '2026-01-16 02:51:43', 'cerrada', 1),
(15, 2, '2026-01-18 16:30:35', '2026-01-18 16:32:59', '00:02:24', '127.0.0.1', 'Desktop', 'Edge', 'Windows', '2026-01-18 16:32:59', 'cerrada', 1),
(16, 2, '2026-01-18 16:32:40', '2026-01-18 16:32:59', '00:00:19', '127.0.0.1', 'Desktop', 'Edge', 'Windows', '2026-01-18 16:32:59', 'cerrada', 1),
(17, 2, '2026-01-18 16:33:06', '2026-01-18 16:56:44', '00:23:38', '127.0.0.1', 'Desktop', 'Edge', 'Windows', '2026-01-18 16:56:44', 'cerrada', 1),
(18, 2, '2026-01-18 16:34:24', '2026-01-18 16:56:44', '00:22:20', '127.0.0.1', 'Desktop', 'Edge', 'Windows', '2026-01-18 16:56:44', 'cerrada', 1),
(19, 2, '2026-01-18 17:01:32', '2026-01-18 17:14:15', '00:12:43', '127.0.0.1', 'Desktop', 'Edge', 'Windows', '2026-01-18 17:14:15', 'cerrada', 1),
(20, 2, '2026-01-18 17:16:50', '2026-01-18 17:35:40', '00:18:50', '127.0.0.1', 'Desktop', 'Edge', 'Windows', '2026-01-18 17:35:40', 'cerrada', 1),
(21, 2, '2026-01-18 17:35:48', '2026-01-22 23:46:45', '102:10:57', '127.0.0.1', 'Desktop', 'Edge', 'Windows', '2026-01-22 23:46:45', 'cerrada', 1),
(22, 2, '2026-01-19 22:13:46', '2026-01-22 23:46:45', '73:32:59', '127.0.0.1', 'Desktop', 'Edge', 'Windows', '2026-01-22 23:46:45', 'cerrada', 1),
(23, 2, '2026-01-22 23:41:22', '2026-01-22 23:46:45', '00:05:23', '127.0.0.1', 'Desktop', 'Edge', 'Windows', '2026-01-22 23:46:45', 'cerrada', 1),
(24, 2, '2026-01-22 23:46:48', '2026-01-26 16:44:32', '88:57:44', '127.0.0.1', 'Desktop', 'Edge', 'Windows', '2026-01-26 16:44:32', 'cerrada', 1),
(25, 2, '2026-01-23 15:15:25', '2026-01-26 16:44:32', '73:29:07', '127.0.0.1', 'Desktop', 'Edge', 'Windows', '2026-01-26 16:44:32', 'cerrada', 1),
(26, 2, '2026-01-26 16:44:20', '2026-01-26 16:44:32', '00:00:12', '127.0.0.1', 'Desktop', 'Edge', 'Windows', '2026-01-26 16:44:32', 'cerrada', 1),
(27, 2, '2026-01-26 17:01:55', NULL, NULL, '127.0.0.1', 'Desktop', 'Edge', 'Windows', '2026-01-26 17:01:55', 'activa', 1),
(28, 3, '2026-01-26 17:29:55', NULL, NULL, '127.0.0.1', 'Desktop', 'Chrome', 'Windows', '2026-01-26 17:29:55', 'activa', 1),
(29, 3, '2026-01-27 00:33:31', NULL, NULL, '127.0.0.1', 'Desktop', 'Chrome', 'Windows', '2026-01-27 00:33:31', 'activa', 1),
(30, 2, '2026-01-27 00:33:39', NULL, NULL, '127.0.0.1', 'Desktop', 'Edge', 'Windows', '2026-01-27 00:33:39', 'activa', 1),
(31, 3, '2026-01-27 01:20:55', NULL, NULL, '127.0.0.1', 'Desktop', 'Chrome', 'Windows', '2026-01-27 01:20:55', 'activa', 1);

-- --------------------------------------------------------

--
-- Estructura de tabla para la tabla `sesiones_juego`
--

CREATE TABLE `sesiones_juego` (
  `id` int(11) NOT NULL,
  `id_usuario` int(11) NOT NULL,
  `id_juego` int(11) NOT NULL,
  `fecha_inicio` datetime NOT NULL DEFAULT current_timestamp(),
  `fecha_fin` datetime DEFAULT NULL,
  `duracion_segundos` int(11) DEFAULT NULL,
  `puntuacion` int(11) DEFAULT 0,
  `nivel_alcanzado` int(11) DEFAULT 1,
  `completado` tinyint(1) DEFAULT 0,
  `estado_antes` varchar(20) DEFAULT NULL COMMENT 'critico, alerta, precaucion, estable, positivo',
  `estado_despues` varchar(20) DEFAULT NULL,
  `mejora_percibida` varchar(20) DEFAULT NULL COMMENT 'mucho_peor, peor, igual, mejor, mucho_mejor',
  `notas` text DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

--
-- Volcado de datos para la tabla `sesiones_juego`
--

INSERT INTO `sesiones_juego` (`id`, `id_usuario`, `id_juego`, `fecha_inicio`, `fecha_fin`, `duracion_segundos`, `puntuacion`, `nivel_alcanzado`, `completado`, `estado_antes`, `estado_despues`, `mejora_percibida`, `notas`) VALUES
(1, 2, 4, '2026-01-20 03:58:42', NULL, NULL, 0, 1, 0, 'estable', NULL, NULL, NULL),
(2, 2, 5, '2026-01-20 03:58:50', NULL, NULL, 0, 1, 0, 'estable', NULL, NULL, NULL),
(3, 2, 1, '2026-01-20 03:59:00', NULL, NULL, 0, 1, 0, 'estable', NULL, NULL, NULL),
(4, 2, 2, '2026-01-20 03:59:14', NULL, NULL, 0, 1, 0, 'estable', NULL, NULL, NULL),
(5, 2, 3, '2026-01-20 03:59:21', NULL, NULL, 0, 1, 0, 'estable', NULL, NULL, NULL),
(6, 2, 2, '2026-01-23 20:42:09', NULL, NULL, 0, 1, 0, 'estable', NULL, NULL, NULL);

-- --------------------------------------------------------

--
-- Estructura de tabla para la tabla `sesion_actividad_grupal`
--

CREATE TABLE `sesion_actividad_grupal` (
  `id_sesion` int(11) NOT NULL,
  `id_actividad` int(11) NOT NULL,
  `id_grupo` int(11) NOT NULL,
  `id_iniciador` int(11) NOT NULL COMMENT 'Usuario que inició la sesión',
  `titulo` varchar(200) NOT NULL,
  `descripcion` text DEFAULT NULL,
  `estado` enum('pendiente','en_progreso','completada','cancelada') DEFAULT 'pendiente',
  `total_participantes` int(11) DEFAULT 0 COMMENT 'Total de miembros al iniciar',
  `participantes_completados` int(11) DEFAULT 0,
  `fecha_inicio` datetime DEFAULT current_timestamp(),
  `fecha_limite` datetime DEFAULT NULL COMMENT 'Fecha límite para completar',
  `fecha_completada` datetime DEFAULT NULL,
  `activo` tinyint(1) DEFAULT 1
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

--
-- Disparadores `sesion_actividad_grupal`
--
DELIMITER $$
CREATE TRIGGER `trg_notificar_sesion_grupal` AFTER INSERT ON `sesion_actividad_grupal` FOR EACH ROW BEGIN
  -- Crear notificaciones para todos los miembros activos del grupo
  INSERT INTO notificaciones (
    id_usuario, 
    tipo_notificacion, 
    titulo, 
    mensaje, 
    icono,
    url_accion, 
    id_referencia, 
    tipo_referencia, 
    prioridad
  )
  SELECT 
    gm.id_usuario,
    'actividad_grupo',
    CONCAT('? Actividad Grupal: ', NEW.titulo),
    CONCAT('Se ha iniciado una actividad de análisis emocional en tu grupo. ¡Graba tu audio para participar!'),
    '?',
    CONCAT('/grupos/', NEW.id_grupo, '/sesion/', NEW.id_sesion),
    NEW.id_sesion,
    'sesion_grupal',
    'alta'
  FROM grupo_miembros gm
  WHERE gm.id_grupo = NEW.id_grupo 
    AND gm.estado = 'activo'
    AND gm.id_usuario != NEW.id_iniciador;
    
  -- Crear registros de participación para todos los miembros
  INSERT INTO participacion_sesion_grupal (id_sesion, id_usuario, notificacion_enviada)
  SELECT NEW.id_sesion, gm.id_usuario, 1
  FROM grupo_miembros gm
  WHERE gm.id_grupo = NEW.id_grupo 
    AND gm.estado = 'activo';
    
  -- Actualizar el total de participantes esperados
  UPDATE sesion_actividad_grupal 
  SET total_participantes = (
    SELECT COUNT(*) FROM grupo_miembros 
    WHERE id_grupo = NEW.id_grupo AND estado = 'activo'
  )
  WHERE id_sesion = NEW.id_sesion;
END
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Estructura de tabla para la tabla `usuario`
--

CREATE TABLE `usuario` (
  `id_usuario` int(11) NOT NULL,
  `nombre` varchar(100) NOT NULL,
  `apellido` varchar(100) NOT NULL,
  `correo` varchar(150) NOT NULL,
  `contrasena` varchar(255) DEFAULT NULL,
  `foto_perfil` varchar(500) DEFAULT NULL,
  `google_uid` varchar(255) DEFAULT NULL,
  `auth_provider` varchar(50) DEFAULT 'local',
  `fecha_registro` date NOT NULL DEFAULT curdate(),
  `fecha_nacimiento` date DEFAULT NULL,
  `fecha_actualizacion` datetime DEFAULT NULL ON UPDATE current_timestamp(),
  `edad` int(11) DEFAULT NULL,
  `usa_medicamentos` tinyint(1) DEFAULT 0,
  `genero` varchar(15) DEFAULT NULL,
  `notificaciones` tinyint(1) DEFAULT 1,
  `activo` tinyint(1) DEFAULT 1,
  `email_verificado` tinyint(1) NOT NULL DEFAULT 0,
  `token_verificacion` varchar(255) DEFAULT NULL,
  `token_verificacion_expira` datetime DEFAULT NULL,
  `token_reset_password` varchar(255) DEFAULT NULL,
  `token_reset_expira` datetime DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

--
-- Volcado de datos para la tabla `usuario`
--

INSERT INTO `usuario` (`id_usuario`, `nombre`, `apellido`, `correo`, `contrasena`, `foto_perfil`, `google_uid`, `auth_provider`, `fecha_registro`, `fecha_nacimiento`, `fecha_actualizacion`, `edad`, `usa_medicamentos`, `genero`, `notificaciones`, `activo`, `email_verificado`, `token_verificacion`, `token_verificacion_expira`, `token_reset_password`, `token_reset_expira`) VALUES
(2, 'Seren', 'Voice', 'john-m130@hotmail.com', 'scrypt:32768:8:1$L0NUOQoY0tFj8VZG$68138f8483e98ab5d79e43a2a0f79dc1bd4d430dde01c58b5d1d62d8821bef27a4f27d515d0b9ae41cd25239710ad0f169999db37786e494e6987a1a1da8c74e', '/uploads/perfiles/f3454a9fc5d448fba2b656c87f51416b.png', NULL, 'local', '2026-01-16', '2000-11-30', '2026-01-23 15:16:12', 25, 0, 'M', 1, 1, 1, NULL, NULL, NULL, NULL),
(3, 'John', 'Montenegro', 'john-m131@hotmail.com', 'scrypt:32768:8:1$1xh9ZTdLBdR38jUF$5d5ecb3fbbd4a70aea841e32fb03ec615a52fd47f177c73361d6789e5d8c7bf97d9039c06a330e0825912930d7274ede0f1776f8c757cb237ba1b0dc5dcf9fe0', NULL, NULL, 'local', '2026-01-16', '2000-11-30', '2026-01-16 02:41:41', 25, 0, 'M', 1, 1, 1, NULL, NULL, NULL, NULL);

-- --------------------------------------------------------

--
-- Estructura Stand-in para la vista `vista_alertas_activas`
-- (Véase abajo para la vista actual)
--
CREATE TABLE `vista_alertas_activas` (
`id_alerta` int(11)
,`nombre` varchar(100)
,`apellido` varchar(100)
,`correo` varchar(150)
,`tipo_alerta` enum('baja','media','alta','critica')
,`tipo_recomendacion` enum('advertencia','critica','informativa')
,`titulo` varchar(200)
,`descripcion` text
,`fecha` date
,`nivel_estres` float
,`nivel_ansiedad` float
,`clasificacion` enum('normal','leve','moderado','alto','muy_alto')
,`emocion_dominante` varchar(50)
);

-- --------------------------------------------------------

--
-- Estructura Stand-in para la vista `vista_analisis_completos`
-- (Véase abajo para la vista actual)
--
CREATE TABLE `vista_analisis_completos` (
`id_analisis` int(11)
,`nombre` varchar(100)
,`apellido` varchar(100)
,`correo` varchar(150)
,`nombre_archivo` varchar(255)
,`duracion_audio` float
,`fecha_grabacion` datetime
,`modelo_usado` varchar(100)
,`fecha_analisis` date
,`estado_analisis` enum('procesando','completado','error')
,`duracion_procesamiento` float
,`nivel_estres` float
,`nivel_ansiedad` float
,`clasificacion` enum('normal','leve','moderado','alto','muy_alto')
,`confianza_modelo` float
,`emocion_dominante` varchar(50)
);

-- --------------------------------------------------------

--
-- Estructura Stand-in para la vista `vista_grupos_estadisticas`
-- (Véase abajo para la vista actual)
--
CREATE TABLE `vista_grupos_estadisticas` (
`id_grupo` int(11)
,`nombre_grupo` varchar(200)
,`tipo_grupo` enum('terapia','apoyo','taller','empresa','educativo','familiar','otro')
,`privacidad` enum('publico','privado','por_invitacion')
,`codigo_acceso` varchar(20)
,`facilitador_nombre` varchar(100)
,`facilitador_apellido` varchar(100)
,`facilitador_correo` varchar(150)
,`fecha_creacion` datetime
,`activo` tinyint(1)
,`total_miembros` bigint(21)
,`max_participantes` int(11)
,`miembros_activos` bigint(21)
,`total_actividades` bigint(21)
,`actividades_completadas` bigint(21)
);

-- --------------------------------------------------------

--
-- Estructura Stand-in para la vista `vista_invitaciones_grupo`
-- (Véase abajo para la vista actual)
--
CREATE TABLE `vista_invitaciones_grupo` (
`id_invitacion` int(11)
,`id_grupo` int(11)
,`id_usuario_invitado` int(11)
,`id_usuario_invita` int(11)
,`estado` enum('pendiente','aceptada','rechazada','expirada','cancelada')
,`mensaje` text
,`rol_propuesto` varchar(50)
,`fecha_invitacion` datetime
,`fecha_respuesta` datetime
,`fecha_expiracion` datetime
,`nombre_grupo` varchar(200)
,`descripcion_grupo` text
,`tipo_grupo` enum('terapia','apoyo','taller','empresa','educativo','familiar','otro')
,`privacidad` enum('publico','privado','por_invitacion')
,`nombre_invitado` varchar(100)
,`apellido_invitado` varchar(100)
,`correo_invitado` varchar(150)
,`foto_invitado` varchar(500)
,`nombre_invitador` varchar(100)
,`apellido_invitador` varchar(100)
,`foto_invitador` varchar(500)
,`total_miembros` bigint(21)
);

-- --------------------------------------------------------

--
-- Estructura Stand-in para la vista `vista_notificaciones_pendientes`
-- (Véase abajo para la vista actual)
--
CREATE TABLE `vista_notificaciones_pendientes` (
`id_notificacion` int(11)
,`id_usuario` int(11)
,`nombre` varchar(100)
,`apellido` varchar(100)
,`correo` varchar(150)
,`tipo_notificacion` enum('invitacion_grupo','actividad_grupo','recordatorio_actividad','recomendacion','alerta_critica','mensaje_facilitador','logro_desbloqueado','recordatorio_analisis','actualizacion_grupo','sistema')
,`titulo` varchar(200)
,`mensaje` text
,`icono` varchar(50)
,`url_accion` varchar(500)
,`prioridad` enum('baja','media','alta','urgente')
,`fecha_creacion` datetime
,`horas_sin_leer` bigint(21)
);

-- --------------------------------------------------------

--
-- Estructura Stand-in para la vista `vista_participaciones_sesion`
-- (Véase abajo para la vista actual)
--
CREATE TABLE `vista_participaciones_sesion` (
`id_participacion` int(11)
,`id_sesion` int(11)
,`id_usuario` int(11)
,`nombre` varchar(100)
,`apellido` varchar(100)
,`foto_perfil` varchar(500)
,`estado` enum('pendiente','grabando','analizando','completado','error')
,`fecha_invitacion` datetime
,`fecha_completado` datetime
,`visto` tinyint(1)
,`emocion_individual` varchar(50)
,`nivel_estres` float
,`nivel_ansiedad` float
,`nivel_felicidad` float
,`confianza` double
);

-- --------------------------------------------------------

--
-- Estructura Stand-in para la vista `vista_participacion_grupos`
-- (Véase abajo para la vista actual)
--
CREATE TABLE `vista_participacion_grupos` (
`id_grupo_miembro` int(11)
,`id_grupo` int(11)
,`nombre_grupo` varchar(200)
,`tipo_grupo` enum('terapia','apoyo','taller','empresa','educativo','familiar','otro')
,`id_usuario` int(11)
,`nombre` varchar(100)
,`apellido` varchar(100)
,`correo` varchar(150)
,`rol_grupo` enum('facilitador','co_facilitador','participante','observador')
,`fecha_ingreso` datetime
,`estado` enum('activo','inactivo','suspendido')
,`actividades_totales` bigint(21)
,`actividades_completadas` bigint(21)
,`porcentaje_completado` decimal(26,2)
);

-- --------------------------------------------------------

--
-- Estructura Stand-in para la vista `vista_sesiones_completas`
-- (Véase abajo para la vista actual)
--
CREATE TABLE `vista_sesiones_completas` (
`sesion_id` int(11)
,`id_usuario` int(11)
,`usuario_nombre` varchar(100)
,`usuario_correo` varchar(150)
,`id_juego` int(11)
,`juego_nombre` varchar(100)
,`tipo_juego` varchar(20)
,`objetivo_emocional` varchar(20)
,`juego_icono` varchar(10)
,`fecha_inicio` datetime
,`fecha_fin` datetime
,`duracion_segundos` int(11)
,`duracion_formato` varchar(26)
,`puntuacion` int(11)
,`nivel_alcanzado` int(11)
,`completado` tinyint(1)
,`estado_antes` varchar(20)
,`estado_despues` varchar(20)
,`mejora_percibida` varchar(20)
,`emoji_mejora` varchar(4)
,`notas` text
);

-- --------------------------------------------------------

--
-- Estructura Stand-in para la vista `vista_sesiones_grupales`
-- (Véase abajo para la vista actual)
--
CREATE TABLE `vista_sesiones_grupales` (
`id_sesion` int(11)
,`id_actividad` int(11)
,`id_grupo` int(11)
,`nombre_grupo` varchar(200)
,`titulo` varchar(200)
,`descripcion` text
,`estado` enum('pendiente','en_progreso','completada','cancelada')
,`total_participantes` int(11)
,`participantes_completados` int(11)
,`porcentaje_completado` decimal(15,1)
,`fecha_inicio` datetime
,`fecha_limite` datetime
,`fecha_completada` datetime
,`iniciador_nombre` varchar(100)
,`iniciador_apellido` varchar(100)
,`id_resultado_grupal` int(11)
,`emocion_predominante` varchar(50)
,`nivel_bienestar_grupal` float
);

-- --------------------------------------------------------

--
-- Estructura Stand-in para la vista `vista_stats_notificaciones`
-- (Véase abajo para la vista actual)
--
CREATE TABLE `vista_stats_notificaciones` (
`id_usuario` int(11)
,`nombre` varchar(100)
,`apellido` varchar(100)
,`total_notificaciones` bigint(21)
,`no_leidas` decimal(22,0)
,`leidas` decimal(22,0)
,`archivadas` decimal(22,0)
,`urgentes_pendientes` decimal(22,0)
,`ultima_notificacion` datetime
);

-- --------------------------------------------------------

--
-- Estructura Stand-in para la vista `vista_usuarios_estadisticas`
-- (Véase abajo para la vista actual)
--
CREATE TABLE `vista_usuarios_estadisticas` (
`id_usuario` int(11)
,`nombre` varchar(100)
,`apellido` varchar(100)
,`correo` varchar(150)
,`fecha_registro` date
,`edad` int(11)
,`total_audios` bigint(21)
,`total_analisis` bigint(21)
,`promedio_estres` double
,`promedio_ansiedad` double
,`ultimo_analisis` date
);

-- --------------------------------------------------------

--
-- Estructura para la vista `vista_alertas_activas`
--
DROP TABLE IF EXISTS `vista_alertas_activas`;

CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` SQL SECURITY DEFINER VIEW `vista_alertas_activas`  AS SELECT `al`.`id_alerta` AS `id_alerta`, `u`.`nombre` AS `nombre`, `u`.`apellido` AS `apellido`, `u`.`correo` AS `correo`, `al`.`tipo_alerta` AS `tipo_alerta`, `al`.`tipo_recomendacion` AS `tipo_recomendacion`, `al`.`titulo` AS `titulo`, `al`.`descripcion` AS `descripcion`, `al`.`fecha` AS `fecha`, `ra`.`nivel_estres` AS `nivel_estres`, `ra`.`nivel_ansiedad` AS `nivel_ansiedad`, `ra`.`clasificacion` AS `clasificacion`, `ra`.`emocion_dominante` AS `emocion_dominante` FROM ((((`alerta_analisis` `al` join `resultado_analisis` `ra` on(`al`.`id_resultado` = `ra`.`id_resultado`)) join `analisis` `an` on(`ra`.`id_analisis` = `an`.`id_analisis`)) join `audio` `au` on(`an`.`id_audio` = `au`.`id_audio`)) join `usuario` `u` on(`au`.`id_usuario` = `u`.`id_usuario`)) WHERE `al`.`activo` = 1 AND `al`.`tipo_alerta` in ('alta','critica') ORDER BY `al`.`fecha_creacion` DESC, `al`.`tipo_alerta` DESC ;

-- --------------------------------------------------------

--
-- Estructura para la vista `vista_analisis_completos`
--
DROP TABLE IF EXISTS `vista_analisis_completos`;

CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` SQL SECURITY DEFINER VIEW `vista_analisis_completos`  AS SELECT `an`.`id_analisis` AS `id_analisis`, `u`.`nombre` AS `nombre`, `u`.`apellido` AS `apellido`, `u`.`correo` AS `correo`, `au`.`nombre_archivo` AS `nombre_archivo`, `au`.`duracion` AS `duracion_audio`, `au`.`fecha_grabacion` AS `fecha_grabacion`, `an`.`modelo_usado` AS `modelo_usado`, `an`.`fecha_analisis` AS `fecha_analisis`, `an`.`estado_analisis` AS `estado_analisis`, `an`.`duracion_procesamiento` AS `duracion_procesamiento`, `ra`.`nivel_estres` AS `nivel_estres`, `ra`.`nivel_ansiedad` AS `nivel_ansiedad`, `ra`.`clasificacion` AS `clasificacion`, `ra`.`confianza_modelo` AS `confianza_modelo`, `ra`.`emocion_dominante` AS `emocion_dominante` FROM (((`analisis` `an` join `audio` `au` on(`an`.`id_audio` = `au`.`id_audio`)) join `usuario` `u` on(`au`.`id_usuario` = `u`.`id_usuario`)) left join `resultado_analisis` `ra` on(`an`.`id_analisis` = `ra`.`id_analisis`)) WHERE `an`.`activo` = 1 AND `au`.`activo` = 1 ORDER BY `an`.`fecha_analisis` DESC ;

-- --------------------------------------------------------

--
-- Estructura para la vista `vista_grupos_estadisticas`
--
DROP TABLE IF EXISTS `vista_grupos_estadisticas`;

CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` SQL SECURITY DEFINER VIEW `vista_grupos_estadisticas`  AS SELECT `g`.`id_grupo` AS `id_grupo`, `g`.`nombre_grupo` AS `nombre_grupo`, `g`.`tipo_grupo` AS `tipo_grupo`, `g`.`privacidad` AS `privacidad`, `g`.`codigo_acceso` AS `codigo_acceso`, `u`.`nombre` AS `facilitador_nombre`, `u`.`apellido` AS `facilitador_apellido`, `u`.`correo` AS `facilitador_correo`, `g`.`fecha_creacion` AS `fecha_creacion`, `g`.`activo` AS `activo`, count(distinct `gm`.`id_usuario`) AS `total_miembros`, `g`.`max_participantes` AS `max_participantes`, count(distinct case when `gm`.`estado` = 'activo' then `gm`.`id_usuario` end) AS `miembros_activos`, count(distinct `ag`.`id_actividad`) AS `total_actividades`, count(distinct case when `ag`.`completada` = 1 then `ag`.`id_actividad` end) AS `actividades_completadas` FROM (((`grupos` `g` join `usuario` `u` on(`g`.`id_facilitador` = `u`.`id_usuario`)) left join `grupo_miembros` `gm` on(`g`.`id_grupo` = `gm`.`id_grupo`)) left join `actividades_grupo` `ag` on(`g`.`id_grupo` = `ag`.`id_grupo`)) WHERE `g`.`activo` = 1 GROUP BY `g`.`id_grupo` ;

-- --------------------------------------------------------

--
-- Estructura para la vista `vista_invitaciones_grupo`
--
DROP TABLE IF EXISTS `vista_invitaciones_grupo`;

CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` SQL SECURITY DEFINER VIEW `vista_invitaciones_grupo`  AS SELECT `ig`.`id_invitacion` AS `id_invitacion`, `ig`.`id_grupo` AS `id_grupo`, `ig`.`id_usuario_invitado` AS `id_usuario_invitado`, `ig`.`id_usuario_invita` AS `id_usuario_invita`, `ig`.`estado` AS `estado`, `ig`.`mensaje` AS `mensaje`, `ig`.`rol_propuesto` AS `rol_propuesto`, `ig`.`fecha_invitacion` AS `fecha_invitacion`, `ig`.`fecha_respuesta` AS `fecha_respuesta`, `ig`.`fecha_expiracion` AS `fecha_expiracion`, `g`.`nombre_grupo` AS `nombre_grupo`, `g`.`descripcion` AS `descripcion_grupo`, `g`.`tipo_grupo` AS `tipo_grupo`, `g`.`privacidad` AS `privacidad`, `ui`.`nombre` AS `nombre_invitado`, `ui`.`apellido` AS `apellido_invitado`, `ui`.`correo` AS `correo_invitado`, `ui`.`foto_perfil` AS `foto_invitado`, `uf`.`nombre` AS `nombre_invitador`, `uf`.`apellido` AS `apellido_invitador`, `uf`.`foto_perfil` AS `foto_invitador`, (select count(0) from `grupo_miembros` `gm` where `gm`.`id_grupo` = `ig`.`id_grupo` and `gm`.`activo` = 1) AS `total_miembros` FROM (((`invitaciones_grupo` `ig` join `grupos` `g` on(`ig`.`id_grupo` = `g`.`id_grupo`)) join `usuario` `ui` on(`ig`.`id_usuario_invitado` = `ui`.`id_usuario`)) join `usuario` `uf` on(`ig`.`id_usuario_invita` = `uf`.`id_usuario`)) WHERE `ig`.`activo` = 1 ;

-- --------------------------------------------------------

--
-- Estructura para la vista `vista_notificaciones_pendientes`
--
DROP TABLE IF EXISTS `vista_notificaciones_pendientes`;

CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` SQL SECURITY DEFINER VIEW `vista_notificaciones_pendientes`  AS SELECT `n`.`id_notificacion` AS `id_notificacion`, `n`.`id_usuario` AS `id_usuario`, `u`.`nombre` AS `nombre`, `u`.`apellido` AS `apellido`, `u`.`correo` AS `correo`, `n`.`tipo_notificacion` AS `tipo_notificacion`, `n`.`titulo` AS `titulo`, `n`.`mensaje` AS `mensaje`, `n`.`icono` AS `icono`, `n`.`url_accion` AS `url_accion`, `n`.`prioridad` AS `prioridad`, `n`.`fecha_creacion` AS `fecha_creacion`, timestampdiff(HOUR,`n`.`fecha_creacion`,current_timestamp()) AS `horas_sin_leer` FROM (`notificaciones` `n` join `usuario` `u` on(`n`.`id_usuario` = `u`.`id_usuario`)) WHERE `n`.`activo` = 1 AND `n`.`leida` = 0 AND `n`.`archivada` = 0 AND (`n`.`fecha_expiracion` is null OR `n`.`fecha_expiracion` > current_timestamp()) ORDER BY `n`.`prioridad` DESC, `n`.`fecha_creacion` DESC ;

-- --------------------------------------------------------

--
-- Estructura para la vista `vista_participaciones_sesion`
--
DROP TABLE IF EXISTS `vista_participaciones_sesion`;

CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` SQL SECURITY DEFINER VIEW `vista_participaciones_sesion`  AS SELECT `psg`.`id_participacion` AS `id_participacion`, `psg`.`id_sesion` AS `id_sesion`, `psg`.`id_usuario` AS `id_usuario`, `u`.`nombre` AS `nombre`, `u`.`apellido` AS `apellido`, `u`.`foto_perfil` AS `foto_perfil`, `psg`.`estado` AS `estado`, `psg`.`fecha_invitacion` AS `fecha_invitacion`, `psg`.`fecha_completado` AS `fecha_completado`, `psg`.`visto` AS `visto`, `ra`.`emocion_dominante` AS `emocion_individual`, `ra`.`nivel_estres` AS `nivel_estres`, `ra`.`nivel_ansiedad` AS `nivel_ansiedad`, `ra`.`nivel_felicidad` AS `nivel_felicidad`, coalesce(`ra`.`confianza_modelo`,0) AS `confianza` FROM ((`participacion_sesion_grupal` `psg` join `usuario` `u` on(`psg`.`id_usuario` = `u`.`id_usuario`)) left join `resultado_analisis` `ra` on(`psg`.`id_resultado` = `ra`.`id_resultado`)) ;

-- --------------------------------------------------------

--
-- Estructura para la vista `vista_participacion_grupos`
--
DROP TABLE IF EXISTS `vista_participacion_grupos`;

CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` SQL SECURITY DEFINER VIEW `vista_participacion_grupos`  AS SELECT `gm`.`id_grupo_miembro` AS `id_grupo_miembro`, `g`.`id_grupo` AS `id_grupo`, `g`.`nombre_grupo` AS `nombre_grupo`, `g`.`tipo_grupo` AS `tipo_grupo`, `u`.`id_usuario` AS `id_usuario`, `u`.`nombre` AS `nombre`, `u`.`apellido` AS `apellido`, `u`.`correo` AS `correo`, `gm`.`rol_grupo` AS `rol_grupo`, `gm`.`fecha_ingreso` AS `fecha_ingreso`, `gm`.`estado` AS `estado`, count(distinct `pa`.`id_participacion`) AS `actividades_totales`, count(distinct case when `pa`.`completada` = 1 then `pa`.`id_participacion` end) AS `actividades_completadas`, CASE WHEN count(distinct `pa`.`id_participacion`) > 0 THEN round(count(distinct case when `pa`.`completada` = 1 then `pa`.`id_participacion` end) * 100.0 / count(distinct `pa`.`id_participacion`),2) ELSE 0 END AS `porcentaje_completado` FROM ((((`grupo_miembros` `gm` join `grupos` `g` on(`gm`.`id_grupo` = `g`.`id_grupo`)) join `usuario` `u` on(`gm`.`id_usuario` = `u`.`id_usuario`)) left join `participacion_actividad` `pa` on(`gm`.`id_usuario` = `pa`.`id_usuario`)) left join `actividades_grupo` `ag` on(`pa`.`id_actividad` = `ag`.`id_actividad` and `ag`.`id_grupo` = `g`.`id_grupo`)) WHERE `gm`.`activo` = 1 AND `g`.`activo` = 1 GROUP BY `gm`.`id_grupo_miembro` ;

-- --------------------------------------------------------

--
-- Estructura para la vista `vista_sesiones_completas`
--
DROP TABLE IF EXISTS `vista_sesiones_completas`;

CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` SQL SECURITY DEFINER VIEW `vista_sesiones_completas`  AS SELECT `sj`.`id` AS `sesion_id`, `sj`.`id_usuario` AS `id_usuario`, `u`.`nombre` AS `usuario_nombre`, `u`.`correo` AS `usuario_correo`, `sj`.`id_juego` AS `id_juego`, `jt`.`nombre` AS `juego_nombre`, `jt`.`tipo_juego` AS `tipo_juego`, `jt`.`objetivo_emocional` AS `objetivo_emocional`, `jt`.`icono` AS `juego_icono`, `sj`.`fecha_inicio` AS `fecha_inicio`, `sj`.`fecha_fin` AS `fecha_fin`, `sj`.`duracion_segundos` AS `duracion_segundos`, concat(floor(`sj`.`duracion_segundos` / 60),'m ',`sj`.`duracion_segundos` MOD 60,'s') AS `duracion_formato`, `sj`.`puntuacion` AS `puntuacion`, `sj`.`nivel_alcanzado` AS `nivel_alcanzado`, `sj`.`completado` AS `completado`, `sj`.`estado_antes` AS `estado_antes`, `sj`.`estado_despues` AS `estado_despues`, `sj`.`mejora_percibida` AS `mejora_percibida`, CASE `sj`.`mejora_percibida` WHEN 'mucho_mejor' THEN 'ðŸ˜Š' WHEN 'mejor' THEN 'ðŸ™‚' WHEN 'igual' THEN 'ðŸ˜' WHEN 'peor' THEN 'ðŸ˜Ÿ' WHEN 'mucho_peor' THEN 'ðŸ˜¢' ELSE 'â“' END AS `emoji_mejora`, `sj`.`notas` AS `notas` FROM ((`sesiones_juego` `sj` join `usuario` `u` on(`sj`.`id_usuario` = `u`.`id_usuario`)) join `juegos_terapeuticos` `jt` on(`sj`.`id_juego` = `jt`.`id_juego`)) ORDER BY `sj`.`fecha_inicio` DESC ;

-- --------------------------------------------------------

--
-- Estructura para la vista `vista_sesiones_grupales`
--
DROP TABLE IF EXISTS `vista_sesiones_grupales`;

CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` SQL SECURITY DEFINER VIEW `vista_sesiones_grupales`  AS SELECT `sag`.`id_sesion` AS `id_sesion`, `sag`.`id_actividad` AS `id_actividad`, `sag`.`id_grupo` AS `id_grupo`, `g`.`nombre_grupo` AS `nombre_grupo`, `sag`.`titulo` AS `titulo`, `sag`.`descripcion` AS `descripcion`, `sag`.`estado` AS `estado`, `sag`.`total_participantes` AS `total_participantes`, `sag`.`participantes_completados` AS `participantes_completados`, CASE WHEN `sag`.`total_participantes` > 0 THEN round(`sag`.`participantes_completados` * 100.0 / `sag`.`total_participantes`,1) ELSE 0 END AS `porcentaje_completado`, `sag`.`fecha_inicio` AS `fecha_inicio`, `sag`.`fecha_limite` AS `fecha_limite`, `sag`.`fecha_completada` AS `fecha_completada`, `u`.`nombre` AS `iniciador_nombre`, `u`.`apellido` AS `iniciador_apellido`, `rg`.`id_resultado_grupal` AS `id_resultado_grupal`, `rg`.`emocion_predominante` AS `emocion_predominante`, `rg`.`nivel_bienestar_grupal` AS `nivel_bienestar_grupal` FROM (((`sesion_actividad_grupal` `sag` join `grupos` `g` on(`sag`.`id_grupo` = `g`.`id_grupo`)) join `usuario` `u` on(`sag`.`id_iniciador` = `u`.`id_usuario`)) left join `resultado_grupal` `rg` on(`sag`.`id_sesion` = `rg`.`id_sesion`)) WHERE `sag`.`activo` = 1 ;

-- --------------------------------------------------------

--
-- Estructura para la vista `vista_stats_notificaciones`
--
DROP TABLE IF EXISTS `vista_stats_notificaciones`;

CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` SQL SECURITY DEFINER VIEW `vista_stats_notificaciones`  AS SELECT `u`.`id_usuario` AS `id_usuario`, `u`.`nombre` AS `nombre`, `u`.`apellido` AS `apellido`, count(0) AS `total_notificaciones`, sum(case when `n`.`leida` = 0 then 1 else 0 end) AS `no_leidas`, sum(case when `n`.`leida` = 1 then 1 else 0 end) AS `leidas`, sum(case when `n`.`archivada` = 1 then 1 else 0 end) AS `archivadas`, sum(case when `n`.`prioridad` = 'urgente' and `n`.`leida` = 0 then 1 else 0 end) AS `urgentes_pendientes`, max(`n`.`fecha_creacion`) AS `ultima_notificacion` FROM (`usuario` `u` left join `notificaciones` `n` on(`u`.`id_usuario` = `n`.`id_usuario` and `n`.`activo` = 1)) WHERE `u`.`activo` = 1 GROUP BY `u`.`id_usuario` ;

-- --------------------------------------------------------

--
-- Estructura para la vista `vista_usuarios_estadisticas`
--
DROP TABLE IF EXISTS `vista_usuarios_estadisticas`;

CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` SQL SECURITY DEFINER VIEW `vista_usuarios_estadisticas`  AS SELECT `u`.`id_usuario` AS `id_usuario`, `u`.`nombre` AS `nombre`, `u`.`apellido` AS `apellido`, `u`.`correo` AS `correo`, `u`.`fecha_registro` AS `fecha_registro`, `u`.`edad` AS `edad`, count(distinct `au`.`id_audio`) AS `total_audios`, count(distinct `an`.`id_analisis`) AS `total_analisis`, avg(`ra`.`nivel_estres`) AS `promedio_estres`, avg(`ra`.`nivel_ansiedad`) AS `promedio_ansiedad`, max(`an`.`fecha_analisis`) AS `ultimo_analisis` FROM (((`usuario` `u` left join `audio` `au` on(`u`.`id_usuario` = `au`.`id_usuario` and `au`.`activo` = 1)) left join `analisis` `an` on(`au`.`id_audio` = `an`.`id_audio` and `an`.`activo` = 1)) left join `resultado_analisis` `ra` on(`an`.`id_analisis` = `ra`.`id_analisis` and `ra`.`activo` = 1)) WHERE `u`.`activo` = 1 GROUP BY `u`.`id_usuario` ;

--
-- Índices para tablas volcadas
--

--
-- Indices de la tabla `actividades_grupo`
--
ALTER TABLE `actividades_grupo`
  ADD PRIMARY KEY (`id_actividad`),
  ADD KEY `id_grupo` (`id_grupo`),
  ADD KEY `id_creador` (`id_creador`),
  ADD KEY `idx_tipo_actividad` (`tipo_actividad`),
  ADD KEY `idx_fecha` (`fecha_inicio`);

--
-- Indices de la tabla `alerta_analisis`
--
ALTER TABLE `alerta_analisis`
  ADD PRIMARY KEY (`id_alerta`),
  ADD KEY `id_resultado` (`id_resultado`),
  ADD KEY `idx_alerta_tipo` (`tipo_alerta`,`activo`,`fecha_creacion`),
  ADD KEY `idx_estado_fecha` (`estado_alerta`,`fecha_creacion`);

--
-- Indices de la tabla `analisis`
--
ALTER TABLE `analisis`
  ADD PRIMARY KEY (`id_analisis`),
  ADD KEY `id_audio` (`id_audio`),
  ADD KEY `idx_analisis_estado` (`estado_analisis`,`activo`);

--
-- Indices de la tabla `audio`
--
ALTER TABLE `audio`
  ADD PRIMARY KEY (`id_audio`),
  ADD KEY `id_usuario` (`id_usuario`),
  ADD KEY `idx_audio_usuario_activo` (`id_usuario`,`activo`,`fecha_grabacion`);

--
-- Indices de la tabla `auditoria_seguridad`
--
ALTER TABLE `auditoria_seguridad`
  ADD PRIMARY KEY (`id_auditoria`),
  ADD KEY `idx_id_usuario` (`id_usuario`),
  ADD KEY `idx_fecha_evento` (`fecha_evento`);

--
-- Indices de la tabla `grupos`
--
ALTER TABLE `grupos`
  ADD PRIMARY KEY (`id_grupo`),
  ADD UNIQUE KEY `codigo_acceso` (`codigo_acceso`),
  ADD KEY `id_facilitador` (`id_facilitador`),
  ADD KEY `idx_tipo_grupo` (`tipo_grupo`),
  ADD KEY `idx_activo` (`activo`),
  ADD KEY `idx_grupos_facilitador` (`id_facilitador`,`activo`);

--
-- Indices de la tabla `grupo_miembros`
--
ALTER TABLE `grupo_miembros`
  ADD PRIMARY KEY (`id_grupo_miembro`),
  ADD UNIQUE KEY `unique_grupo_usuario` (`id_grupo`,`id_usuario`),
  ADD KEY `id_usuario` (`id_usuario`),
  ADD KEY `idx_rol_grupo` (`rol_grupo`),
  ADD KEY `idx_estado` (`estado`),
  ADD KEY `idx_grupo_miembros_estado` (`id_grupo`,`estado`,`activo`);

--
-- Indices de la tabla `historial_alerta`
--
ALTER TABLE `historial_alerta`
  ADD PRIMARY KEY (`id_historial`),
  ADD KEY `idx_alerta_fecha` (`id_alerta`,`fecha_accion`);

--
-- Indices de la tabla `invitaciones_grupo`
--
ALTER TABLE `invitaciones_grupo`
  ADD PRIMARY KEY (`id_invitacion`),
  ADD UNIQUE KEY `uk_invitacion_pendiente` (`id_grupo`,`id_usuario_invitado`,`estado`),
  ADD KEY `idx_invitacion_usuario` (`id_usuario_invitado`),
  ADD KEY `idx_invitacion_grupo` (`id_grupo`),
  ADD KEY `idx_invitacion_estado` (`estado`),
  ADD KEY `idx_invitacion_fecha` (`fecha_invitacion`),
  ADD KEY `fk_invitacion_invitador` (`id_usuario_invita`),
  ADD KEY `idx_invitaciones_pendientes` (`id_usuario_invitado`,`estado`,`activo`);

--
-- Indices de la tabla `juegos_terapeuticos`
--
ALTER TABLE `juegos_terapeuticos`
  ADD PRIMARY KEY (`id_juego`),
  ADD KEY `idx_tipo` (`tipo_juego`),
  ADD KEY `idx_objetivo` (`objetivo_emocional`),
  ADD KEY `idx_activo` (`activo`);

--
-- Indices de la tabla `notificaciones`
--
ALTER TABLE `notificaciones`
  ADD PRIMARY KEY (`id_notificacion`),
  ADD KEY `idx_usuario_activo` (`id_usuario`,`activo`,`leida`),
  ADD KEY `idx_tipo` (`tipo_notificacion`),
  ADD KEY `idx_fecha` (`fecha_creacion`),
  ADD KEY `idx_referencia` (`tipo_referencia`,`id_referencia`),
  ADD KEY `idx_prioridad` (`prioridad`,`leida`),
  ADD KEY `idx_notif_usuario_fecha` (`id_usuario`,`fecha_creacion`),
  ADD KEY `idx_notif_tipo_fecha` (`tipo_notificacion`,`fecha_creacion`),
  ADD KEY `idx_notif_leida_activo` (`leida`,`activo`,`fecha_creacion`);

--
-- Indices de la tabla `participacion_actividad`
--
ALTER TABLE `participacion_actividad`
  ADD PRIMARY KEY (`id_participacion`),
  ADD UNIQUE KEY `unique_actividad_usuario` (`id_actividad`,`id_usuario`),
  ADD KEY `id_usuario` (`id_usuario`),
  ADD KEY `idx_completada` (`completada`);

--
-- Indices de la tabla `participacion_sesion_grupal`
--
ALTER TABLE `participacion_sesion_grupal`
  ADD PRIMARY KEY (`id_participacion`),
  ADD UNIQUE KEY `uk_sesion_usuario` (`id_sesion`,`id_usuario`),
  ADD KEY `idx_participacion_sesion` (`id_sesion`),
  ADD KEY `idx_participacion_usuario` (`id_usuario`),
  ADD KEY `idx_participacion_estado` (`estado`),
  ADD KEY `fk_participacion_audio` (`id_audio`),
  ADD KEY `fk_participacion_analisis` (`id_analisis`),
  ADD KEY `fk_participacion_resultado` (`id_resultado`),
  ADD KEY `idx_participacion_usuario_estado` (`id_usuario`,`estado`);

--
-- Indices de la tabla `plantillas_notificacion`
--
ALTER TABLE `plantillas_notificacion`
  ADD PRIMARY KEY (`id_plantilla`),
  ADD UNIQUE KEY `codigo` (`codigo`),
  ADD KEY `idx_codigo` (`codigo`),
  ADD KEY `idx_tipo` (`tipo_notificacion`);

--
-- Indices de la tabla `preferencias_notificacion`
--
ALTER TABLE `preferencias_notificacion`
  ADD PRIMARY KEY (`id_preferencia`),
  ADD UNIQUE KEY `unique_usuario` (`id_usuario`);

--
-- Indices de la tabla `recomendaciones`
--
ALTER TABLE `recomendaciones`
  ADD PRIMARY KEY (`id_recomendacion`),
  ADD KEY `id_resultado` (`id_resultado`);

--
-- Indices de la tabla `refresh_token`
--
ALTER TABLE `refresh_token`
  ADD PRIMARY KEY (`id_refresh_token`),
  ADD UNIQUE KEY `token_hash` (`token_hash`),
  ADD KEY `idx_usuario` (`id_usuario`),
  ADD KEY `idx_token_hash` (`token_hash`),
  ADD KEY `idx_expiracion` (`fecha_expiracion`),
  ADD KEY `idx_activo` (`activo`,`revocado`),
  ADD KEY `idx_usuario_activo` (`id_usuario`,`activo`,`revocado`,`fecha_expiracion`);

--
-- Indices de la tabla `reporte`
--
ALTER TABLE `reporte`
  ADD PRIMARY KEY (`id_reporte`),
  ADD KEY `id_usuario` (`id_usuario`);

--
-- Indices de la tabla `reporte_resultado`
--
ALTER TABLE `reporte_resultado`
  ADD PRIMARY KEY (`id_reporte_resultado`),
  ADD UNIQUE KEY `unique_report_result` (`id_reporte`,`id_resultado`),
  ADD KEY `id_resultado` (`id_resultado`);

--
-- Indices de la tabla `resultado_analisis`
--
ALTER TABLE `resultado_analisis`
  ADD PRIMARY KEY (`id_resultado`),
  ADD KEY `id_analisis` (`id_analisis`),
  ADD KEY `idx_resultado_clasificacion` (`clasificacion`,`activo`);

--
-- Indices de la tabla `resultado_grupal`
--
ALTER TABLE `resultado_grupal`
  ADD PRIMARY KEY (`id_resultado_grupal`),
  ADD UNIQUE KEY `uk_resultado_sesion` (`id_sesion`),
  ADD KEY `idx_resultado_grupo` (`id_grupo`);

--
-- Indices de la tabla `rol`
--
ALTER TABLE `rol`
  ADD PRIMARY KEY (`id_rol`),
  ADD UNIQUE KEY `nombre_rol` (`nombre_rol`);

--
-- Indices de la tabla `rol_usuario`
--
ALTER TABLE `rol_usuario`
  ADD PRIMARY KEY (`id_rol_usuario`),
  ADD UNIQUE KEY `unique_user_role` (`id_usuario`,`id_rol`),
  ADD KEY `id_rol` (`id_rol`),
  ADD KEY `id_admin_asigna` (`id_admin_asigna`);

--
-- Indices de la tabla `sesion`
--
ALTER TABLE `sesion`
  ADD PRIMARY KEY (`id_sesion`),
  ADD KEY `id_usuario` (`id_usuario`),
  ADD KEY `idx_sesion_usuario_activa` (`id_usuario`,`estado`,`activo`);

--
-- Indices de la tabla `sesiones_juego`
--
ALTER TABLE `sesiones_juego`
  ADD PRIMARY KEY (`id`),
  ADD KEY `idx_usuario` (`id_usuario`),
  ADD KEY `idx_juego` (`id_juego`),
  ADD KEY `idx_fecha` (`fecha_inicio`),
  ADD KEY `idx_completado` (`completado`);

--
-- Indices de la tabla `sesion_actividad_grupal`
--
ALTER TABLE `sesion_actividad_grupal`
  ADD PRIMARY KEY (`id_sesion`),
  ADD KEY `idx_sesion_actividad` (`id_actividad`),
  ADD KEY `idx_sesion_grupo` (`id_grupo`),
  ADD KEY `idx_sesion_estado` (`estado`),
  ADD KEY `idx_sesion_fecha` (`fecha_inicio`),
  ADD KEY `fk_sesion_iniciador` (`id_iniciador`),
  ADD KEY `idx_sesion_grupo_activo` (`id_grupo`,`activo`,`estado`);

--
-- Indices de la tabla `usuario`
--
ALTER TABLE `usuario`
  ADD PRIMARY KEY (`id_usuario`),
  ADD UNIQUE KEY `correo` (`correo`),
  ADD UNIQUE KEY `google_uid` (`google_uid`),
  ADD KEY `idx_usuario_auth` (`auth_provider`,`google_uid`);

--
-- AUTO_INCREMENT de las tablas volcadas
--

--
-- AUTO_INCREMENT de la tabla `actividades_grupo`
--
ALTER TABLE `actividades_grupo`
  MODIFY `id_actividad` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=6;

--
-- AUTO_INCREMENT de la tabla `alerta_analisis`
--
ALTER TABLE `alerta_analisis`
  MODIFY `id_alerta` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT de la tabla `analisis`
--
ALTER TABLE `analisis`
  MODIFY `id_analisis` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=8;

--
-- AUTO_INCREMENT de la tabla `audio`
--
ALTER TABLE `audio`
  MODIFY `id_audio` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=8;

--
-- AUTO_INCREMENT de la tabla `auditoria_seguridad`
--
ALTER TABLE `auditoria_seguridad`
  MODIFY `id_auditoria` int(10) UNSIGNED NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=31;

--
-- AUTO_INCREMENT de la tabla `grupos`
--
ALTER TABLE `grupos`
  MODIFY `id_grupo` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=2;

--
-- AUTO_INCREMENT de la tabla `grupo_miembros`
--
ALTER TABLE `grupo_miembros`
  MODIFY `id_grupo_miembro` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=4;

--
-- AUTO_INCREMENT de la tabla `historial_alerta`
--
ALTER TABLE `historial_alerta`
  MODIFY `id_historial` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT de la tabla `invitaciones_grupo`
--
ALTER TABLE `invitaciones_grupo`
  MODIFY `id_invitacion` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=3;

--
-- AUTO_INCREMENT de la tabla `juegos_terapeuticos`
--
ALTER TABLE `juegos_terapeuticos`
  MODIFY `id_juego` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=6;

--
-- AUTO_INCREMENT de la tabla `notificaciones`
--
ALTER TABLE `notificaciones`
  MODIFY `id_notificacion` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=32;

--
-- AUTO_INCREMENT de la tabla `participacion_actividad`
--
ALTER TABLE `participacion_actividad`
  MODIFY `id_participacion` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=5;

--
-- AUTO_INCREMENT de la tabla `participacion_sesion_grupal`
--
ALTER TABLE `participacion_sesion_grupal`
  MODIFY `id_participacion` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT de la tabla `plantillas_notificacion`
--
ALTER TABLE `plantillas_notificacion`
  MODIFY `id_plantilla` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=12;

--
-- AUTO_INCREMENT de la tabla `preferencias_notificacion`
--
ALTER TABLE `preferencias_notificacion`
  MODIFY `id_preferencia` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=2;

--
-- AUTO_INCREMENT de la tabla `recomendaciones`
--
ALTER TABLE `recomendaciones`
  MODIFY `id_recomendacion` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=29;

--
-- AUTO_INCREMENT de la tabla `refresh_token`
--
ALTER TABLE `refresh_token`
  MODIFY `id_refresh_token` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=32;

--
-- AUTO_INCREMENT de la tabla `reporte`
--
ALTER TABLE `reporte`
  MODIFY `id_reporte` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT de la tabla `reporte_resultado`
--
ALTER TABLE `reporte_resultado`
  MODIFY `id_reporte_resultado` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT de la tabla `resultado_analisis`
--
ALTER TABLE `resultado_analisis`
  MODIFY `id_resultado` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=8;

--
-- AUTO_INCREMENT de la tabla `resultado_grupal`
--
ALTER TABLE `resultado_grupal`
  MODIFY `id_resultado_grupal` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT de la tabla `rol`
--
ALTER TABLE `rol`
  MODIFY `id_rol` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=3;

--
-- AUTO_INCREMENT de la tabla `rol_usuario`
--
ALTER TABLE `rol_usuario`
  MODIFY `id_rol_usuario` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=3;

--
-- AUTO_INCREMENT de la tabla `sesion`
--
ALTER TABLE `sesion`
  MODIFY `id_sesion` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=32;

--
-- AUTO_INCREMENT de la tabla `sesiones_juego`
--
ALTER TABLE `sesiones_juego`
  MODIFY `id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=7;

--
-- AUTO_INCREMENT de la tabla `sesion_actividad_grupal`
--
ALTER TABLE `sesion_actividad_grupal`
  MODIFY `id_sesion` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT de la tabla `usuario`
--
ALTER TABLE `usuario`
  MODIFY `id_usuario` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=4;

--
-- Restricciones para tablas volcadas
--

--
-- Filtros para la tabla `actividades_grupo`
--
ALTER TABLE `actividades_grupo`
  ADD CONSTRAINT `actividades_grupo_ibfk_1` FOREIGN KEY (`id_grupo`) REFERENCES `grupos` (`id_grupo`) ON DELETE CASCADE,
  ADD CONSTRAINT `actividades_grupo_ibfk_2` FOREIGN KEY (`id_creador`) REFERENCES `usuario` (`id_usuario`) ON DELETE CASCADE;

--
-- Filtros para la tabla `alerta_analisis`
--
ALTER TABLE `alerta_analisis`
  ADD CONSTRAINT `alerta_analisis_ibfk_1` FOREIGN KEY (`id_resultado`) REFERENCES `resultado_analisis` (`id_resultado`) ON DELETE CASCADE;

--
-- Filtros para la tabla `analisis`
--
ALTER TABLE `analisis`
  ADD CONSTRAINT `analisis_ibfk_1` FOREIGN KEY (`id_audio`) REFERENCES `audio` (`id_audio`) ON DELETE CASCADE;

--
-- Filtros para la tabla `audio`
--
ALTER TABLE `audio`
  ADD CONSTRAINT `audio_ibfk_1` FOREIGN KEY (`id_usuario`) REFERENCES `usuario` (`id_usuario`) ON DELETE CASCADE;

--
-- Filtros para la tabla `grupos`
--
ALTER TABLE `grupos`
  ADD CONSTRAINT `grupos_ibfk_1` FOREIGN KEY (`id_facilitador`) REFERENCES `usuario` (`id_usuario`) ON DELETE CASCADE;

--
-- Filtros para la tabla `grupo_miembros`
--
ALTER TABLE `grupo_miembros`
  ADD CONSTRAINT `grupo_miembros_ibfk_1` FOREIGN KEY (`id_grupo`) REFERENCES `grupos` (`id_grupo`) ON DELETE CASCADE,
  ADD CONSTRAINT `grupo_miembros_ibfk_2` FOREIGN KEY (`id_usuario`) REFERENCES `usuario` (`id_usuario`) ON DELETE CASCADE;

--
-- Filtros para la tabla `historial_alerta`
--
ALTER TABLE `historial_alerta`
  ADD CONSTRAINT `historial_alerta_ibfk_1` FOREIGN KEY (`id_alerta`) REFERENCES `alerta_analisis` (`id_alerta`) ON DELETE CASCADE;

--
-- Filtros para la tabla `invitaciones_grupo`
--
ALTER TABLE `invitaciones_grupo`
  ADD CONSTRAINT `fk_invitacion_grupo` FOREIGN KEY (`id_grupo`) REFERENCES `grupos` (`id_grupo`) ON DELETE CASCADE,
  ADD CONSTRAINT `fk_invitacion_invitador` FOREIGN KEY (`id_usuario_invita`) REFERENCES `usuario` (`id_usuario`) ON DELETE CASCADE,
  ADD CONSTRAINT `fk_invitacion_usuario` FOREIGN KEY (`id_usuario_invitado`) REFERENCES `usuario` (`id_usuario`) ON DELETE CASCADE;

--
-- Filtros para la tabla `notificaciones`
--
ALTER TABLE `notificaciones`
  ADD CONSTRAINT `notificaciones_ibfk_1` FOREIGN KEY (`id_usuario`) REFERENCES `usuario` (`id_usuario`) ON DELETE CASCADE;

--
-- Filtros para la tabla `participacion_actividad`
--
ALTER TABLE `participacion_actividad`
  ADD CONSTRAINT `participacion_actividad_ibfk_1` FOREIGN KEY (`id_actividad`) REFERENCES `actividades_grupo` (`id_actividad`) ON DELETE CASCADE,
  ADD CONSTRAINT `participacion_actividad_ibfk_2` FOREIGN KEY (`id_usuario`) REFERENCES `usuario` (`id_usuario`) ON DELETE CASCADE;

--
-- Filtros para la tabla `participacion_sesion_grupal`
--
ALTER TABLE `participacion_sesion_grupal`
  ADD CONSTRAINT `fk_participacion_analisis` FOREIGN KEY (`id_analisis`) REFERENCES `analisis` (`id_analisis`) ON DELETE SET NULL,
  ADD CONSTRAINT `fk_participacion_audio` FOREIGN KEY (`id_audio`) REFERENCES `audio` (`id_audio`) ON DELETE SET NULL,
  ADD CONSTRAINT `fk_participacion_resultado` FOREIGN KEY (`id_resultado`) REFERENCES `resultado_analisis` (`id_resultado`) ON DELETE SET NULL,
  ADD CONSTRAINT `fk_participacion_sesion` FOREIGN KEY (`id_sesion`) REFERENCES `sesion_actividad_grupal` (`id_sesion`) ON DELETE CASCADE,
  ADD CONSTRAINT `fk_participacion_usuario` FOREIGN KEY (`id_usuario`) REFERENCES `usuario` (`id_usuario`) ON DELETE CASCADE;

--
-- Filtros para la tabla `preferencias_notificacion`
--
ALTER TABLE `preferencias_notificacion`
  ADD CONSTRAINT `preferencias_notificacion_ibfk_1` FOREIGN KEY (`id_usuario`) REFERENCES `usuario` (`id_usuario`) ON DELETE CASCADE;

--
-- Filtros para la tabla `recomendaciones`
--
ALTER TABLE `recomendaciones`
  ADD CONSTRAINT `recomendaciones_ibfk_1` FOREIGN KEY (`id_resultado`) REFERENCES `resultado_analisis` (`id_resultado`) ON DELETE CASCADE;

--
-- Filtros para la tabla `refresh_token`
--
ALTER TABLE `refresh_token`
  ADD CONSTRAINT `refresh_token_ibfk_1` FOREIGN KEY (`id_usuario`) REFERENCES `usuario` (`id_usuario`) ON DELETE CASCADE;

--
-- Filtros para la tabla `reporte`
--
ALTER TABLE `reporte`
  ADD CONSTRAINT `reporte_ibfk_1` FOREIGN KEY (`id_usuario`) REFERENCES `usuario` (`id_usuario`) ON DELETE CASCADE;

--
-- Filtros para la tabla `reporte_resultado`
--
ALTER TABLE `reporte_resultado`
  ADD CONSTRAINT `reporte_resultado_ibfk_1` FOREIGN KEY (`id_reporte`) REFERENCES `reporte` (`id_reporte`) ON DELETE CASCADE,
  ADD CONSTRAINT `reporte_resultado_ibfk_2` FOREIGN KEY (`id_resultado`) REFERENCES `resultado_analisis` (`id_resultado`) ON DELETE CASCADE;

--
-- Filtros para la tabla `resultado_analisis`
--
ALTER TABLE `resultado_analisis`
  ADD CONSTRAINT `resultado_analisis_ibfk_1` FOREIGN KEY (`id_analisis`) REFERENCES `analisis` (`id_analisis`) ON DELETE CASCADE;

--
-- Filtros para la tabla `resultado_grupal`
--
ALTER TABLE `resultado_grupal`
  ADD CONSTRAINT `fk_resultado_grupo` FOREIGN KEY (`id_grupo`) REFERENCES `grupos` (`id_grupo`) ON DELETE CASCADE,
  ADD CONSTRAINT `fk_resultado_sesion` FOREIGN KEY (`id_sesion`) REFERENCES `sesion_actividad_grupal` (`id_sesion`) ON DELETE CASCADE;

--
-- Filtros para la tabla `rol_usuario`
--
ALTER TABLE `rol_usuario`
  ADD CONSTRAINT `rol_usuario_ibfk_1` FOREIGN KEY (`id_usuario`) REFERENCES `usuario` (`id_usuario`) ON DELETE CASCADE,
  ADD CONSTRAINT `rol_usuario_ibfk_2` FOREIGN KEY (`id_rol`) REFERENCES `rol` (`id_rol`) ON DELETE CASCADE,
  ADD CONSTRAINT `rol_usuario_ibfk_3` FOREIGN KEY (`id_admin_asigna`) REFERENCES `usuario` (`id_usuario`) ON DELETE SET NULL;

--
-- Filtros para la tabla `sesion`
--
ALTER TABLE `sesion`
  ADD CONSTRAINT `sesion_ibfk_1` FOREIGN KEY (`id_usuario`) REFERENCES `usuario` (`id_usuario`) ON DELETE CASCADE;

--
-- Filtros para la tabla `sesiones_juego`
--
ALTER TABLE `sesiones_juego`
  ADD CONSTRAINT `sesiones_juego_ibfk_1` FOREIGN KEY (`id_usuario`) REFERENCES `usuario` (`id_usuario`) ON DELETE CASCADE,
  ADD CONSTRAINT `sesiones_juego_ibfk_2` FOREIGN KEY (`id_juego`) REFERENCES `juegos_terapeuticos` (`id_juego`) ON DELETE CASCADE;

--
-- Filtros para la tabla `sesion_actividad_grupal`
--
ALTER TABLE `sesion_actividad_grupal`
  ADD CONSTRAINT `fk_sesion_actividad` FOREIGN KEY (`id_actividad`) REFERENCES `actividades_grupo` (`id_actividad`) ON DELETE CASCADE,
  ADD CONSTRAINT `fk_sesion_grupo` FOREIGN KEY (`id_grupo`) REFERENCES `grupos` (`id_grupo`) ON DELETE CASCADE,
  ADD CONSTRAINT `fk_sesion_iniciador` FOREIGN KEY (`id_iniciador`) REFERENCES `usuario` (`id_usuario`) ON DELETE CASCADE;
COMMIT;

/*!40101 SET CHARACTER_SET_CLIENT=@OLD_CHARACTER_SET_CLIENT */;
/*!40101 SET CHARACTER_SET_RESULTS=@OLD_CHARACTER_SET_RESULTS */;
/*!40101 SET COLLATION_CONNECTION=@OLD_COLLATION_CONNECTION */;
