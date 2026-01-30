-- =============================================================================
-- PROYECTO: Sistema Único de Atención Ciudadana (SUAC) — CABA
-- Base de datos: PostgreSQL
-- Descripción: Análisis operativo de tickets, canales, backlog y geografía
-- Tabla principal: solicitudes
-- Autor: Oscar Iván Bocanegra
-- Última actualización: 2025
-- =============================================================================


-- =============================================================================
-- SECCIÓN 0: PREPARACIÓN — TABLA, ÍNDICES Y VISTA BASE
-- =============================================================================

CREATE TABLE IF NOT EXISTS solicitudes (
    nro_solicitud       TEXT,
    periodo             BIGINT,
    categoria           TEXT,
    prestacion          TEXT,
    tipo                TEXT,
    fecha_ingreso       TEXT,       -- se castea a DATE en las queries
    hora_ingreso        TEXT,
    comuna              FLOAT,
    barrio              TEXT,
    calle               TEXT,
    altura              FLOAT,
    esquina_proxima     TEXT,
    canal               TEXT,
    long                TEXT,
    lat                 TEXT,
    genero              TEXT,
    estado_general      TEXT
);

-- Índices
CREATE INDEX IF NOT EXISTS idx_sol_fecha     ON solicitudes (fecha_ingreso);
CREATE INDEX IF NOT EXISTS idx_sol_canal     ON solicitudes (canal);
CREATE INDEX IF NOT EXISTS idx_sol_categoria ON solicitudes (categoria);
CREATE INDEX IF NOT EXISTS idx_sol_estado    ON solicitudes (estado_general);
CREATE INDEX IF NOT EXISTS idx_sol_comuna    ON solicitudes (comuna);
CREATE INDEX IF NOT EXISTS idx_sol_tipo      ON solicitudes (tipo);


-- Vista base con fecha, hora y coordenadas parseadas
-- Evita castear en cada query individual
CREATE OR REPLACE VIEW v_solicitudes AS
SELECT
    nro_solicitud,
    periodo,
    categoria,
    prestacion,
    tipo,
    -- Fecha: acepta formato ISO (YYYY-MM-DD) y DD/MM/YYYY
    CASE
        WHEN fecha_ingreso ~ '^\d{4}-\d{2}-\d{2}$'   THEN fecha_ingreso::DATE
        WHEN fecha_ingreso ~ '^\d{1,2}/\d{1,2}/\d{4}$' THEN TO_DATE(fecha_ingreso, 'DD/MM/YYYY')
        ELSE NULL
    END                                                                    AS fecha,
    -- Hora: acepta formato 12h (AM/PM) y 24h
    CASE
        WHEN hora_ingreso ~* 'am|pm'
            THEN TO_TIMESTAMP(hora_ingreso, 'HH:MI:SS AM')::TIME
        ELSE hora_ingreso::TIME
    END                                                                    AS hora,
    -- Campos derivados de fecha
    EXTRACT(YEAR FROM
        CASE
            WHEN fecha_ingreso ~ '^\d{4}-\d{2}-\d{2}$' THEN fecha_ingreso::DATE
            ELSE TO_DATE(fecha_ingreso, 'DD/MM/YYYY')
        END
    )::INT                                                                 AS anio,
    EXTRACT(MONTH FROM
        CASE
            WHEN fecha_ingreso ~ '^\d{4}-\d{2}-\d{2}$' THEN fecha_ingreso::DATE
            ELSE TO_DATE(fecha_ingreso, 'DD/MM/YYYY')
        END
    )::INT                                                                 AS mes,
    -- ISO DOW: 1 = Lunes … 7 = Domingo
    EXTRACT(ISODOW FROM
        CASE
            WHEN fecha_ingreso ~ '^\d{4}-\d{2}-\d{2}$' THEN fecha_ingreso::DATE
            ELSE TO_DATE(fecha_ingreso, 'DD/MM/YYYY')
        END
    )::INT                                                                 AS dia_semana_iso,
    -- Hora numérica derivada del campo hora_ingreso
    EXTRACT(HOUR FROM
        CASE
            WHEN hora_ingreso ~* 'am|pm'
                THEN TO_TIMESTAMP(hora_ingreso, 'HH:MI:SS AM')
            ELSE TO_TIMESTAMP(hora_ingreso, 'HH24:MI:SS')
        END
    )::INT                                                                 AS hora_num,
    canal,
    comuna::INT                                                            AS comuna,
    barrio,
    genero,
    estado_general,
    (estado_general = 'Cerrado')::INT                                     AS is_closed,
    (estado_general = 'Abierto')::INT                                     AS is_open,
    NULLIF(REPLACE(long, ',', '.'), '')::FLOAT                            AS longitud,
    NULLIF(REPLACE(lat,  ',', '.'), '')::FLOAT                            AS latitud
FROM solicitudes
WHERE fecha_ingreso IS NOT NULL
  AND fecha_ingreso != '';


-- =============================================================================
-- SECCIÓN 1: KPIs GLOBALES
-- =============================================================================

-- 1.1 Resumen ejecutivo en una sola consulta
SELECT
    COUNT(*)                                                               AS total_tickets,
    SUM(CASE WHEN anio = 2024 THEN 1 ELSE 0 END)                         AS tickets_2024,
    SUM(CASE WHEN anio = 2025 THEN 1 ELSE 0 END)                         AS tickets_2025,
    ROUND(
        ((SUM(CASE WHEN anio = 2025 THEN 1 ELSE 0 END)::FLOAT
        / NULLIF(SUM(CASE WHEN anio = 2024 THEN 1 ELSE 0 END), 0) - 1) * 100)::NUMERIC, 1
    )                                                                      AS crecimiento_yoy_pct,
    SUM(is_closed)                                                        AS total_cerrados,
    SUM(is_open)                                                          AS total_abiertos,
    ROUND(AVG(is_closed) * 100, 2)                                       AS tasa_cierre_global_pct,
    COUNT(DISTINCT canal)                                                  AS canales_activos,
    COUNT(DISTINCT categoria)                                              AS categorias_activas,
    COUNT(DISTINCT COALESCE(comuna::TEXT, 'sin_comuna'))                  AS comunas_activas
FROM v_solicitudes;


-- 1.2 Evolución mensual de tickets
SELECT
    anio,
    mes,
    TO_CHAR(DATE(anio || '-' || LPAD(mes::TEXT, 2, '0') || '-01'), 'YYYY-MM')
                                                                           AS year_month,
    COUNT(*)                                                               AS tickets,
    SUM(is_closed)                                                        AS cerrados,
    SUM(is_open)                                                          AS abiertos,
    ROUND(AVG(is_closed) * 100, 1)                                       AS tasa_cierre_pct,
    COUNT(*) - LAG(COUNT(*)) OVER (ORDER BY anio, mes)                   AS delta_mes_anterior
FROM v_solicitudes
GROUP BY anio, mes
ORDER BY anio, mes;


-- 1.3 Variación año a año por mes (comparativa estacional)
WITH monthly AS (
    SELECT
        anio,
        mes,
        COUNT(*) AS tickets
    FROM v_solicitudes
    GROUP BY anio, mes
)
SELECT
    m25.mes,
    TO_CHAR(TO_DATE(m25.mes::TEXT, 'MM'), 'TMMonth')                     AS nombre_mes,
    m24.tickets                                                            AS tickets_2024,
    m25.tickets                                                            AS tickets_2025,
    m25.tickets - m24.tickets                                              AS diferencia,
    ROUND(
        ((m25.tickets::FLOAT / NULLIF(m24.tickets, 0) - 1) * 100)::NUMERIC, 1
    )                                                                      AS variacion_pct
FROM monthly m25
LEFT JOIN monthly m24 ON m24.mes = m25.mes AND m24.anio = 2024
WHERE m25.anio = 2025
ORDER BY m25.mes;


-- =============================================================================
-- SECCIÓN 2: ANÁLISIS DE CANALES
-- =============================================================================

-- 2.1 Performance por canal (volumen + tasa de cierre)
SELECT
    canal,
    COUNT(*)                                                               AS total,
    SUM(is_closed)                                                        AS cerrados,
    SUM(is_open)                                                          AS abiertos,
    ROUND(AVG(is_closed) * 100, 1)                                       AS tasa_cierre_pct,
    ROUND(
        SUM(is_closed)::FLOAT / SUM(COUNT(*)) OVER() * 100, 1
    )                                                                      AS pct_del_total
FROM v_solicitudes
GROUP BY canal
HAVING COUNT(*) >= 100
ORDER BY total DESC;


-- 2.2 Canal por año — detección de canales nuevos o discontinuados
SELECT
    canal,
    SUM(CASE WHEN anio = 2024 THEN 1 ELSE 0 END)                        AS tickets_2024,
    SUM(CASE WHEN anio = 2025 THEN 1 ELSE 0 END)                        AS tickets_2025,
    CASE
        WHEN SUM(CASE WHEN anio = 2024 THEN 1 ELSE 0 END) = 0 THEN 'Nuevo en 2025'
        WHEN SUM(CASE WHEN anio = 2025 THEN 1 ELSE 0 END) = 0 THEN 'Solo en 2024'
        ELSE 'Ambos años'
    END                                                                    AS estado_canal
FROM v_solicitudes
GROUP BY canal
ORDER BY tickets_2025 DESC NULLS LAST;


-- 2.3 Patrón horario por canal (para heatmap)
SELECT
    canal,
    hora_num                                                               AS hora,
    COUNT(*)                                                               AS tickets,
    ROUND(
        (COUNT(*)::FLOAT / SUM(COUNT(*)) OVER (PARTITION BY canal) * 100)::NUMERIC, 2
    )                                                                      AS pct_del_canal
FROM v_solicitudes
WHERE canal IN ('GCS Web', 'Boti', 'Call Center', 'APP', 'App BA 147')
  AND hora_num IS NOT NULL
GROUP BY canal, hora_num
ORDER BY canal, hora_num;


-- 2.4 Distribución de género por canal
SELECT
    canal,
    SUM(CASE WHEN genero = 'Femenino'  THEN 1 ELSE 0 END)               AS femenino,
    SUM(CASE WHEN genero = 'Masculino' THEN 1 ELSE 0 END)               AS masculino,
    SUM(CASE WHEN genero = 'Otros'     THEN 1 ELSE 0 END)               AS otros,
    COUNT(*)                                                               AS total,
    ROUND(
        (SUM(CASE WHEN genero = 'Femenino' THEN 1 ELSE 0 END)::FLOAT
        / NULLIF(SUM(CASE WHEN genero IN ('Femenino', 'Masculino') THEN 1 ELSE 0 END), 0)
        * 100)::NUMERIC, 1
    )                                                                      AS pct_femenino
FROM v_solicitudes
WHERE genero IN ('Femenino', 'Masculino', 'Otros')
GROUP BY canal
HAVING COUNT(*) >= 5000
ORDER BY total DESC;


-- =============================================================================
-- SECCIÓN 3: ANÁLISIS DE CATEGORÍAS Y TIPOS
-- =============================================================================

-- 3.1 Top 15 categorías con métricas completas
SELECT
    categoria,
    COUNT(*)                                                               AS total,
    SUM(is_closed)                                                        AS cerrados,
    SUM(is_open)                                                          AS abiertos,
    ROUND(AVG(is_closed) * 100, 1)                                       AS tasa_cierre_pct,
    ROUND(AVG(is_open)   * 100, 1)                                       AS pct_backlog,
    RANK() OVER (ORDER BY COUNT(*) DESC)                                  AS ranking_volumen,
    RANK() OVER (ORDER BY AVG(is_open) DESC)                             AS ranking_backlog
FROM v_solicitudes
GROUP BY categoria
ORDER BY total DESC
LIMIT 15;


-- 3.2 Categorías con mayor crecimiento YoY
-- Mínimo 100 tickets en 2024 para evitar distorsión de categorías nuevas
SELECT
    categoria,
    SUM(CASE WHEN anio = 2024 THEN 1 ELSE 0 END)                        AS tickets_2024,
    SUM(CASE WHEN anio = 2025 THEN 1 ELSE 0 END)                        AS tickets_2025,
    SUM(CASE WHEN anio = 2025 THEN 1 ELSE 0 END)
    - SUM(CASE WHEN anio = 2024 THEN 1 ELSE 0 END)                      AS crecimiento_abs,
    ROUND(
        ((SUM(CASE WHEN anio = 2025 THEN 1 ELSE 0 END)::FLOAT
        / NULLIF(SUM(CASE WHEN anio = 2024 THEN 1 ELSE 0 END), 0) - 1) * 100)::NUMERIC, 1
    )                                                                      AS crecimiento_pct
FROM v_solicitudes
GROUP BY categoria
HAVING SUM(CASE WHEN anio = 2024 THEN 1 ELSE 0 END) >= 100
ORDER BY crecimiento_pct DESC NULLS LAST
LIMIT 15;


-- 3.3 Tasa de cierre por tipo de solicitud (con benchmark vs. promedio global)
SELECT
    tipo,
    COUNT(*)                                                               AS total,
    SUM(is_closed)                                                        AS cerrados,
    SUM(is_open)                                                          AS abiertos,
    ROUND(AVG(is_closed) * 100, 1)                                       AS tasa_cierre_pct,
    ROUND(AVG(is_closed) * 100, 1)
    - ROUND((SELECT AVG(is_closed) * 100 FROM v_solicitudes), 1)        AS delta_vs_promedio
FROM v_solicitudes
GROUP BY tipo
ORDER BY tasa_cierre_pct DESC;


-- 3.4 Matriz categoría × canal (top combinaciones)
SELECT
    categoria,
    canal,
    COUNT(*)                                                               AS tickets,
    ROUND(AVG(is_closed) * 100, 1)                                       AS tasa_cierre_pct
FROM v_solicitudes
GROUP BY categoria, canal
HAVING COUNT(*) >= 500
ORDER BY tickets DESC
LIMIT 30;


-- =============================================================================
-- SECCIÓN 4: BACKLOG OPERATIVO
-- =============================================================================

-- 4.1 Top 20 prestaciones con mayor acumulación de pendientes
--     Excluye prestaciones con 100% abierto (ej. encuestas permanentes)
WITH backlog AS (
    SELECT
        prestacion,
        categoria,
        COUNT(*)       AS total,
        SUM(is_open)   AS pendientes,
        SUM(is_closed) AS resueltos
    FROM v_solicitudes
    GROUP BY prestacion, categoria
)
SELECT
    prestacion,
    categoria,
    total,
    pendientes,
    resueltos,
    ROUND((pendientes::FLOAT / NULLIF(total, 0) * 100)::NUMERIC, 1)     AS pct_backlog,
    CASE
        WHEN pendientes::FLOAT / NULLIF(total, 0) >= 0.60 THEN 'CRÍTICO'
        WHEN pendientes::FLOAT / NULLIF(total, 0) >= 0.30 THEN 'ALTO'
        WHEN pendientes::FLOAT / NULLIF(total, 0) >= 0.10 THEN 'MODERADO'
        ELSE                                                   'BAJO'
    END                                                                    AS prioridad
FROM backlog
WHERE pendientes >= 500
  AND pendientes::FLOAT / NULLIF(total, 0) < 1.0
ORDER BY pendientes DESC
LIMIT 20;


-- 4.2 Backlog por categoría con semáforo de prioridad
SELECT
    categoria,
    SUM(is_open)                                                          AS pendientes,
    SUM(is_closed)                                                        AS resueltos,
    COUNT(*)                                                               AS total,
    ROUND(AVG(is_open) * 100, 1)                                         AS pct_backlog,
    CASE
        WHEN AVG(is_open) >= 0.50 THEN 'CRÍTICO'
        WHEN AVG(is_open) >= 0.20 THEN 'ALTO'
        WHEN AVG(is_open) >= 0.05 THEN 'MODERADO'
        ELSE                           'BAJO'
    END                                                                    AS semaforo
FROM v_solicitudes
GROUP BY categoria
ORDER BY pendientes DESC;


-- 4.3 Concentración del backlog — regla 80/20
WITH cat_backlog AS (
    SELECT
        categoria,
        SUM(is_open) AS pendientes
    FROM v_solicitudes
    GROUP BY categoria
),
ranked AS (
    SELECT
        categoria,
        pendientes,
        SUM(pendientes) OVER ()                                            AS total_backlog,
        SUM(pendientes) OVER (
            ORDER BY pendientes DESC
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        )                                                                  AS cumsum
    FROM cat_backlog
    ORDER BY pendientes DESC
)
SELECT
    categoria,
    pendientes,
    ROUND((pendientes::FLOAT / total_backlog * 100)::NUMERIC, 2)        AS pct_del_backlog,
    ROUND((cumsum::FLOAT     / total_backlog * 100)::NUMERIC, 1)        AS pct_acumulado,
    CASE
        WHEN cumsum::FLOAT / total_backlog <= 0.80 THEN 'Top 80%'
        ELSE ''
    END                                                                    AS top80
FROM ranked;


-- =============================================================================
-- SECCIÓN 5: ANÁLISIS GEOGRÁFICO POR COMUNAS
-- =============================================================================

-- 5.1 KPIs por comuna
SELECT
    comuna,
    COUNT(*)                                                               AS total,
    SUM(is_closed)                                                        AS cerrados,
    SUM(is_open)                                                          AS abiertos,
    ROUND(AVG(is_closed) * 100, 1)                                       AS tasa_cierre_pct,
    ROUND(AVG(is_open)   * 100, 1)                                       AS pct_backlog,
    COUNT(DISTINCT categoria)                                              AS categorias_activas,
    COUNT(DISTINCT canal)                                                  AS canales_usados,
    RANK() OVER (ORDER BY COUNT(*) DESC)                                  AS rank_volumen,
    RANK() OVER (ORDER BY AVG(is_closed) DESC)                           AS rank_eficiencia
FROM v_solicitudes
WHERE comuna IS NOT NULL
GROUP BY comuna
ORDER BY total DESC;


-- 5.2 Top 3 categorías por comuna (para mapa de calor)
WITH ranked_cats AS (
    SELECT
        comuna,
        categoria,
        COUNT(*) AS tickets,
        ROW_NUMBER() OVER (PARTITION BY comuna ORDER BY COUNT(*) DESC)   AS rn
    FROM v_solicitudes
    WHERE comuna IS NOT NULL
    GROUP BY comuna, categoria
)
SELECT
    comuna,
    MAX(CASE WHEN rn = 1 THEN categoria END) AS cat_rank_1,
    MAX(CASE WHEN rn = 2 THEN categoria END) AS cat_rank_2,
    MAX(CASE WHEN rn = 3 THEN categoria END) AS cat_rank_3
FROM ranked_cats
WHERE rn <= 3
GROUP BY comuna
ORDER BY comuna;


-- 5.3 Distribución de canales por comuna
SELECT
    comuna,
    canal,
    COUNT(*)                                                               AS tickets,
    ROUND(
        (COUNT(*)::FLOAT / SUM(COUNT(*)) OVER (PARTITION BY comuna) * 100)::NUMERIC, 1
    )                                                                      AS pct_en_comuna
FROM v_solicitudes
WHERE comuna IS NOT NULL
GROUP BY comuna, canal
ORDER BY comuna, tickets DESC;


-- =============================================================================
-- SECCIÓN 6: ANÁLISIS TEMPORAL AVANZADO
-- =============================================================================

-- 6.1 Distribución horaria total y comparativa por año
SELECT
    hora_num                                                               AS hora,
    SUM(CASE WHEN anio = 2024 THEN 1 ELSE 0 END)                        AS tickets_2024,
    SUM(CASE WHEN anio = 2025 THEN 1 ELSE 0 END)                        AS tickets_2025,
    COUNT(*)                                                               AS total,
    ROUND(
        (COUNT(*)::FLOAT / SUM(COUNT(*)) OVER() * 100)::NUMERIC, 2
    )                                                                      AS pct_total
FROM v_solicitudes
WHERE hora_num IS NOT NULL
GROUP BY hora_num
ORDER BY hora_num;


-- 6.2 Distribución por día de la semana
SELECT
    dia_semana_iso                                                         AS dow_iso,
    CASE dia_semana_iso
        WHEN 1 THEN 'Lunes'
        WHEN 2 THEN 'Martes'
        WHEN 3 THEN 'Miercoles'
        WHEN 4 THEN 'Jueves'
        WHEN 5 THEN 'Viernes'
        WHEN 6 THEN 'Sabado'
        WHEN 7 THEN 'Domingo'
    END                                                                    AS dia,
    COUNT(*)                                                               AS tickets,
    ROUND(
        (COUNT(*)::FLOAT / SUM(COUNT(*)) OVER() * 100)::NUMERIC, 2
    )                                                                      AS pct_total,
    CASE
        WHEN dia_semana_iso IN (6, 7) THEN 'Fin de semana'
        ELSE 'Dia habil'
    END                                                                    AS tipo_dia
FROM v_solicitudes
WHERE dia_semana_iso IS NOT NULL
GROUP BY dia_semana_iso
ORDER BY dia_semana_iso;


-- 6.3 Tendencia con media móvil de 28 días y suma acumulada de 7 días
WITH daily AS (
    SELECT
        fecha,
        COUNT(*) AS tickets
    FROM v_solicitudes
    WHERE fecha IS NOT NULL
    GROUP BY fecha
)
SELECT
    fecha,
    tickets,
    AVG(tickets) OVER (
        ORDER BY fecha
        ROWS BETWEEN 27 PRECEDING AND CURRENT ROW
    )::INT                                                                 AS media_movil_28d,
    SUM(tickets) OVER (
        ORDER BY fecha
        ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
    )                                                                      AS suma_7d
FROM daily
ORDER BY fecha;


-- =============================================================================
-- SECCIÓN 7: QUERIES OPTIMIZADAS PARA POWER BI
-- =============================================================================

-- PBI-01: Tabla principal desnormalizada (Import Mode)
--         Usar como tabla base en el modelo de datos
SELECT
    nro_solicitud,
    anio,
    mes,
    fecha,
    hora_num,
    dia_semana_iso,
    CASE dia_semana_iso
        WHEN 1 THEN 'Lunes'
        WHEN 2 THEN 'Martes'
        WHEN 3 THEN 'Miercoles'
        WHEN 4 THEN 'Jueves'
        WHEN 5 THEN 'Viernes'
        WHEN 6 THEN 'Sabado'
        ELSE        'Domingo'
    END                                                                    AS dia_nombre,
    categoria,
    prestacion,
    tipo,
    canal,
    COALESCE(comuna::INT::TEXT, 'Sin datos')                             AS comuna,
    COALESCE(barrio, 'Sin datos')                                        AS barrio,
    COALESCE(genero, 'Sin datos')                                        AS genero,
    estado_general,
    is_closed,
    is_open,
    -- Flags adicionales para segmentación rápida en slicers
    CASE
        WHEN dia_semana_iso IN (6, 7) THEN 'Fin de semana'
        ELSE 'Dia habil'
    END                                                                    AS tipo_dia,
    CASE
        WHEN hora_num BETWEEN  7 AND 12 THEN 'Manana (7-12h)'
        WHEN hora_num BETWEEN 13 AND 17 THEN 'Tarde (13-17h)'
        WHEN hora_num BETWEEN 18 AND 22 THEN 'Noche (18-22h)'
        ELSE                                 'Madrugada (23-6h)'
    END                                                                    AS franja_horaria,
    CASE
        WHEN canal IN ('GCS Web', 'Boti', 'APP', 'App BA 147') THEN 'Digital'
        WHEN canal IN ('Call Center')                           THEN 'Telefonico'
        WHEN canal IN (
            'Comuna', 'UAC', 'Operador', 'Operador GCBA',
            'Participacion ciudadana', 'Cercania'
        )                                                       THEN 'Presencial'
        ELSE                                                         'Sistema interno'
    END                                                                    AS tipo_canal
FROM v_solicitudes;


-- PBI-02: Dimensión Canal
SELECT DISTINCT
    canal,
    CASE
        WHEN canal IN ('GCS Web', 'Boti', 'APP', 'App BA 147')          THEN 'Digital'
        WHEN canal = 'Call Center'                                        THEN 'Telefonico'
        WHEN canal IN ('SISEP', 'Operador GCBA', 'Operador FIXIT',
                       'Lista Seg', 'PIA')                               THEN 'Interno'
        ELSE                                                              'Presencial / Mixto'
    END                                                                    AS tipo_canal,
    CASE
        WHEN canal IN ('GCS Web', 'Boti', 'APP', 'App BA 147', 'Call Center')
        THEN TRUE
        ELSE FALSE
    END                                                                    AS es_masivo
FROM solicitudes
WHERE canal IS NOT NULL
  AND canal != '';


-- PBI-03: Dimensión Tiempo (DateTable)
SELECT
    d::DATE                                                                AS fecha,
    EXTRACT(YEAR    FROM d)::INT                                          AS anio,
    EXTRACT(QUARTER FROM d)::INT                                          AS trimestre,
    EXTRACT(MONTH   FROM d)::INT                                          AS mes,
    TO_CHAR(d, 'TMMonth')                                                 AS mes_nombre,
    EXTRACT(WEEK    FROM d)::INT                                          AS semana_iso,
    EXTRACT(ISODOW  FROM d)::INT                                          AS dia_semana,
    TO_CHAR(d, 'TMDay')                                                   AS dia_nombre,
    CASE
        WHEN EXTRACT(ISODOW FROM d) IN (6, 7) THEN 'Fin de semana'
        ELSE 'Dia habil'
    END                                                                    AS tipo_dia,
    TO_CHAR(d, 'YYYY-MM')                                                 AS year_month,
    TO_CHAR(d, 'YYYY-"Q"Q')                                              AS year_quarter
FROM generate_series(
    '2024-01-01'::DATE,
    '2025-12-31'::DATE,
    '1 day'::INTERVAL
) d;


-- PBI-04: Medidas precalculadas (tabla de referencia para tarjetas)
SELECT 'Tasa de Cierre Global'  AS medida, ROUND(AVG(is_closed) * 100, 1)::FLOAT      AS valor, '%'          AS unidad FROM v_solicitudes
UNION ALL
SELECT 'Total Tickets',                    COUNT(*)::FLOAT,                                                  'tickets'     FROM v_solicitudes
UNION ALL
SELECT 'Tickets 2024',                     SUM(CASE WHEN anio = 2024 THEN 1 ELSE 0 END)::FLOAT,             'tickets'     FROM v_solicitudes
UNION ALL
SELECT 'Tickets 2025',                     SUM(CASE WHEN anio = 2025 THEN 1 ELSE 0 END)::FLOAT,             'tickets'     FROM v_solicitudes
UNION ALL
SELECT 'Backlog Total',                    SUM(is_open)::FLOAT,                                              'tickets'     FROM v_solicitudes
UNION ALL
SELECT 'Canales Activos',                  COUNT(DISTINCT canal)::FLOAT,                                     'canales'     FROM v_solicitudes
UNION ALL
SELECT 'Categorias Activas',               COUNT(DISTINCT categoria)::FLOAT,                                 'categorias'  FROM v_solicitudes;


-- PBI-05: Resumen por categoría para treemap / tarjetas
SELECT
    categoria,
    COUNT(*)                                                               AS total,
    SUM(is_open)                                                          AS backlog,
    ROUND(AVG(is_open)   * 100, 1)                                       AS pct_backlog,
    ROUND(AVG(is_closed) * 100, 1)                                       AS tasa_cierre_pct,
    SUM(CASE WHEN anio = 2024 THEN 1 ELSE 0 END)                        AS tickets_2024,
    SUM(CASE WHEN anio = 2025 THEN 1 ELSE 0 END)                        AS tickets_2025
FROM v_solicitudes
GROUP BY categoria
ORDER BY total DESC;


-- PBI-06: Coordenadas por comuna para mapa
--         Centroides aproximados en WGS84 (CABA)
WITH centroides AS (
    SELECT * FROM (VALUES
        ( 1, -34.618, -58.370), ( 2, -34.583, -58.393),
        ( 3, -34.615, -58.408), ( 4, -34.641, -58.401),
        ( 5, -34.617, -58.430), ( 6, -34.605, -58.435),
        ( 7, -34.641, -58.436), ( 8, -34.661, -58.468),
        ( 9, -34.648, -58.495), (10, -34.625, -58.502),
        (11, -34.606, -58.490), (12, -34.587, -58.486),
        (13, -34.563, -58.455), (14, -34.583, -58.428),
        (15, -34.604, -58.461)
    ) AS t(comuna, lat, lon)
),
stats AS (
    SELECT
        comuna,
        COUNT(*)                        AS total,
        SUM(is_open)                    AS backlog,
        ROUND(AVG(is_closed) * 100, 1) AS tasa_cierre_pct
    FROM v_solicitudes
    WHERE comuna IS NOT NULL
    GROUP BY comuna
)
SELECT
    c.comuna,
    c.lat,
    c.lon,
    s.total,
    s.backlog,
    s.tasa_cierre_pct
FROM centroides c
JOIN stats s ON s.comuna = c.comuna
ORDER BY c.comuna;