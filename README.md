# 🏙️ SUACI / BA Colaborativa — Análisis de Experiencia Ciudadana y Backlog Operativo

> **Portfolio Project** · Sistema Único de Atención Ciudadana · Ciudad de Buenos Aires · 2024–2025

Análisis end-to-end de 2.242.679 registros de solicitudes ciudadanas con el objetivo de evaluar tiempos de resolución (SLA), entender el comportamiento del usuario según el canal elegido e identificar los principales cuellos de botella operativos para proponer una estrategia de optimización de recursos.

---

## 📊 Resultados clave

| KPI | Valor |
|---|---|
| Tickets totales (2024–2025) | 2,24 millones |
| Tickets en 2025 | ~1,46 millones |
| Crecimiento YoY | +86 % |
| Tasa de cierre global | 89,56 % |
| Tickets abiertos (backlog) | 234.059 |
| Canales activos | 17 |

**Canales por volumen:** GCS Web (844K) · Boti (611K) · Call Center (311K) · APP (184K) · App BA 147 (129K)

**Top categorías:** Higiene · Denuncia Vial · Desarrollo Urbano · Arbolado · MDA

**Principales hallazgos:**
- Pico de **228K tickets en marzo 2025** (Desarrollo Urbano × 10) — posible ingesta masiva automatizada
- **Reparación de vereda** con 27.585 pendientes y 69% de backlog — cuello de botella operativo #1
- **Comunas 4 y 7** con menor tasa de cierre (≈89%) — requieren redistribución de cuadrillas
- **Tipo Reporte** con 6,3% de tasa de cierre por ausencia de regla de cierre automático en el chatbot

---

## 🗂 Estructura del repositorio

```
suaci-ba-2024-2025/
│
├── notebook.ipynb        # EDA completo en Python (carga, limpieza, visualizaciones, conclusiones)
├── queries.sql           # Consultas PostgreSQL (KPIs, canales, categorías, backlog, geografía, Power BI)
├── index.html            # Dashboard web interactivo (Leaflet + Chart.js)
└── dashboard.pdf         # Capturas del informe Power BI (5 páginas)
```

---

## 🔧 Stack tecnológico

| Herramienta | Uso |
|---|---|
| **Python** · pandas, numpy, matplotlib, seaborn | EDA, feature engineering, visualizaciones |
| **PostgreSQL** | Almacenamiento, KPIs, análisis de backlog y geografía |
| **Power BI** | Dashboard ejecutivo interactivo (5 páginas) |
| **HTML / Leaflet / Chart.js** | Dashboard web standalone |

---

## 📁 Descripción de archivos

### `notebook.ipynb`
Análisis exploratorio en 8 secciones:

| Sección | Descripción |
|---|---|
| 1. Setup & Carga | Unión de 14 archivos CSV, parseo de fechas, limpieza |
| 2. EDA General | KPIs globales, distribuciones por canal, categoría y estado |
| 3. Análisis Temporal | Tendencias mensuales, distribución horaria y por día de semana |
| 4. Eficiencia de Canales | Volumen, tasa de cierre, heatmap canal × hora, perfil de género por canal |
| 5. Categorías & SLA | Ranking por volumen y backlog, tasa de cierre por tipo de solicitud |
| 6. Backlog Operativo | Ranking de prestaciones por tickets pendientes y % de backlog |
| 7. Análisis Geográfico | Métricas por comuna, mapa de calor categoría × comuna |
| 8. Conclusiones | Hallazgos clave y recomendaciones operativas |

### `queries.sql`
Script PostgreSQL con 8 secciones:
0. **Preparación** — tabla `solicitudes`, índices y vista base `v_solicitudes` con parseo flexible de fechas (ISO y DD/MM/YYYY) y horas (12h/24h)
1. **KPIs globales** — resumen ejecutivo, evolución mensual, variación YoY por mes
2. **Análisis de canales** — performance, detección de canales nuevos/discontinuados, patrón horario, género por canal
3. **Categorías y tipos** — top 15, crecimiento YoY por categoría, tasa de cierre por tipo, matriz categoría × canal
4. **Backlog operativo** — ranking de prestaciones con prioridad (CRÍTICO / ALTO / MODERADO / BAJO)
5. **Geografía por comunas** — tickets, backlog, tasa de cierre y top categorías por comuna
6. **Análisis temporal avanzado** — serie diaria, hora pico por canal, patrones día hábil vs. fin de semana
7. **Vistas para Power BI** — `v_fact_solicitudes`, `v_dim_canales`, `v_dim_categorias`, `v_backlog_prestaciones`

### `index.html`
Dashboard web autocontenido con mapa de comunas (Leaflet), gráficos de volumen por canal y backlog por categoría (Chart.js).

### `dashboard.pdf`
Informe Power BI con 5 páginas:
- **Panorama General** — KPIs, tickets 2024 vs. 2025 por mes, cerrados vs. abiertos, top 5 categorías
- **Eficiencia de Canales** — volumen, tasa de cierre, patrón horario Boti/Call Center/GCS Web, género por canal
- **Categorías y Tipos** — top 10 por volumen, comparativa YoY, tasa de cierre por tipo, % backlog por categoría
- **Backlog Operativo** — ranking de prestaciones con prioridad, top 15 pendientes, backlog total (42,39%)
- **Distribución Geográfica** — mapa de comunas CABA, tickets y tasa de cierre por comuna

---

## 🗃 Esquema de la tabla principal

```sql
CREATE TABLE solicitudes (
    nro_solicitud   TEXT,
    periodo         BIGINT,
    categoria       TEXT,
    prestacion      TEXT,
    tipo            TEXT,           -- Servicio | Denuncia | Solicitud | Queja | Reporte
    fecha_ingreso   TEXT,           -- soporta ISO (YYYY-MM-DD) y DD/MM/YYYY
    hora_ingreso    TEXT,           -- soporta formato 12h (AM/PM) y 24h
    comuna          FLOAT,
    barrio          TEXT,
    calle           TEXT,
    canal           TEXT,
    long            TEXT,
    lat             TEXT,
    genero          TEXT,           -- Masculino | Femenino | Otros
    estado_general  TEXT            -- Cerrado | Abierto
);
```

---

## 🚀 Recomendaciones operativas

| # | Acción | Prioridad |
|---|---|---|
| 1 | Excluir encuestas Boti del SLA global o auto-cerrarlas a las 48 h | Alta |
| 2 | Reforzar cuadrillas de veredas en comunas 4, 7 y 11 | Alta |
| 3 | Implementar SLA diferenciado para Salud — derivar a gestión hospitalaria | Alta |
| 4 | Regla de negocio para tipo Reporte: cierre automático post-respuesta del ciudadano | Media |
| 5 | Investigar pico de Desarrollo Urbano en marzo 2025 — posible integración no documentada | Media |
| 6 | Potenciar canales digitales para reducir dependencia del Call Center en horario pico | Media |

---

## 📄 Fuente de datos

Datos de solicitudes SUACI y BA Colaborativa publicados por el **Gobierno de la Ciudad de Buenos Aires (GCBA)** bajo licencia abierta.
🔗 [data.buenosaires.gob.ar](https://data.buenosaires.gob.ar)

---

*Autor: Oscar Iván Bocanegra · 2025*
