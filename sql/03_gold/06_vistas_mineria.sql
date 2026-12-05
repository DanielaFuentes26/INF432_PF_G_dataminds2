/* INF432 - DataMinds2 | Rol B
   Vistas de preparacion para Prophet, ARIMA y K-means.
   Requiere las dimensiones y los hechos de Oro. No modifica sus filas.
   Los dias anteriores a la primera venta positiva se excluyen de las
   vistas analiticas por tienda (aproximacion, no apertura confirmada).
   sales mide unidades o kg segun familia, nunca ingresos monetarios.
*/
USE DW_StoreSales;
GO

CREATE OR ALTER VIEW gold.vw_ventas_tienda
AS
SELECT v.fecha_key, f.fecha, v.tienda_key, t.store_nbr,
       SUM(v.sales) AS ventas,
       SUM(CONVERT(BIGINT,v.onpromotion)) AS productos_promocion,
       SUM(CASE WHEN v.onpromotion > 0 THEN v.sales
                ELSE CONVERT(DECIMAL(18,3),0) END) AS ventas_filas_con_promocion,
       COUNT_BIG(*) AS filas_familia
FROM gold.fact_ventas AS v
JOIN gold.dim_fecha AS f ON f.fecha_key = v.fecha_key
JOIN gold.dim_tienda AS t ON t.tienda_key = v.tienda_key
WHERE v.fecha_key <> -1 AND v.tienda_key <> -1 AND v.familia_key <> -1
  AND f.fecha >= t.fecha_primera_venta
GROUP BY v.fecha_key, f.fecha, v.tienda_key, t.store_nbr;
GO

CREATE OR ALTER VIEW gold.vw_ventas_familia
AS
SELECT v.fecha_key, f.fecha, v.familia_key, fa.family,
       SUM(v.sales) AS ventas,
       SUM(CONVERT(BIGINT,v.onpromotion)) AS productos_promocion,
       COUNT_BIG(*) AS tiendas_con_registro
FROM gold.fact_ventas AS v
JOIN gold.dim_fecha AS f ON f.fecha_key = v.fecha_key
JOIN gold.dim_tienda AS t ON t.tienda_key = v.tienda_key
JOIN gold.dim_familia AS fa ON fa.familia_key = v.familia_key
WHERE v.fecha_key <> -1 AND v.tienda_key <> -1 AND v.familia_key <> -1
  AND f.fecha >= t.fecha_primera_venta
GROUP BY v.fecha_key, f.fecha, v.familia_key, fa.family;
GO

CREATE OR ALTER VIEW gold.vw_ventas_diarias
AS
SELECT fecha_key, fecha, SUM(ventas) AS ventas,
       SUM(productos_promocion) AS productos_promocion,
       COUNT_BIG(*) AS tiendas_con_registro
FROM gold.vw_ventas_tienda
GROUP BY fecha_key, fecha;
GO

/* Una fila por fecha-tienda observada. Los eventos trasladados no cuentan
   en su fecha original. Los dias de trabajo se identifican por separado.
   Se agrega antes de unir cualquier medida de ventas o transacciones. */
CREATE OR ALTER VIEW gold.vw_eventos_tienda
AS
WITH eventos AS (
    SELECT e.fecha_key, e.cantidad, d.[type], d.locale, d.locale_name
    FROM gold.fact_eventos AS e
    JOIN gold.dim_evento AS d ON d.evento_key = e.evento_key
    WHERE d.transferred = 0 AND e.evento_key <> -1 AND e.fecha_key <> -1
)
SELECT v.fecha_key, v.fecha, v.tienda_key, v.store_nbr,
       SUM(CASE WHEN UPPER(e.[type]) <> N'WORK DAY' THEN e.cantidad ELSE 0 END) AS cantidad_eventos,
       SUM(CASE WHEN UPPER(e.[type]) IN (N'HOLIDAY',N'TRANSFER',N'ADDITIONAL',N'BRIDGE')
                THEN e.cantidad ELSE 0 END) AS cantidad_feriados,
       SUM(CASE WHEN UPPER(e.[type]) = N'WORK DAY' THEN e.cantidad ELSE 0 END) AS cantidad_dias_trabajo,
       CONVERT(BIT,MAX(CASE WHEN UPPER(e.[type]) IN (N'HOLIDAY',N'TRANSFER',N'ADDITIONAL',N'BRIDGE')
                            THEN 1 ELSE 0 END)) AS es_feriado_aplicable
FROM gold.vw_ventas_tienda AS v
JOIN gold.dim_tienda AS t ON t.tienda_key = v.tienda_key
LEFT JOIN eventos AS e ON e.fecha_key = v.fecha_key AND (
    UPPER(e.locale) = N'NATIONAL'
    OR (UPPER(e.locale) = N'REGIONAL' AND e.locale_name COLLATE Latin1_General_100_CI_AI = t.[state] COLLATE Latin1_General_100_CI_AI)
    OR (UPPER(e.locale) = N'LOCAL' AND e.locale_name COLLATE Latin1_General_100_CI_AI = t.city COLLATE Latin1_General_100_CI_AI)
)
GROUP BY v.fecha_key, v.fecha, v.tienda_key, v.store_nbr;
GO

/* Serie nacional diaria candidata para AMBOS pronosticos. Conserva los
   huecos del calendario como NULL, nunca como cero inventado. El tratamiento
   de los huecos y la particion temporal se documentaran en los notebooks.
   El petroleo/promociones son contexto: no usar valores futuros observados
   como regresores en la evaluacion de un pronostico. */
CREATE OR ALTER VIEW gold.vw_mineria_forecast
AS
WITH rango AS (
    SELECT MIN(fecha) AS desde, MAX(fecha) AS hasta FROM gold.vw_ventas_diarias
)
SELECT d.fecha_key, d.fecha AS ds, v.ventas AS y,
       CONVERT(BIT,CASE WHEN v.fecha_key IS NULL THEN 0 ELSE 1 END) AS observado,
       v.tiendas_con_registro, v.productos_promocion,
       d.es_fin_semana, d.es_feriado_nacional,
       p.precio_cotizado, p.precio_ultimo_conocido, p.es_cotizado
FROM gold.dim_fecha AS d
CROSS JOIN rango AS r
LEFT JOIN gold.vw_ventas_diarias AS v ON v.fecha_key = d.fecha_key
LEFT JOIN gold.fact_petroleo AS p ON p.fecha_key = d.fecha_key
WHERE d.fecha_key <> -1 AND d.fecha BETWEEN r.desde AND r.hasta;
GO

/* Segmentacion comparable: periodo comun desde la ultima primera venta
   positiva hasta el fin observado. Una fila por tienda con datos.
   No se imputan transacciones faltantes como cero. La cobertura se conserva
   para decidir en Python que variables/tiendas son comparables.
   El identificador, el cluster original y el tipo no son variables numericas
   de entrenamiento. La seleccion y estandarizacion se hara en el notebook. */
CREATE OR ALTER VIEW gold.vw_mineria_clustering
AS
WITH rango AS (
    SELECT (SELECT MAX(fecha_primera_venta) FROM gold.dim_tienda WHERE tienda_key <> -1) AS desde,
           (SELECT MAX(fecha) FROM gold.vw_ventas_diarias) AS hasta
), cobertura AS (
    SELECT COUNT_BIG(*) AS dias_nacionales_observados
    FROM gold.vw_ventas_diarias AS v CROSS JOIN rango AS r
    WHERE v.fecha BETWEEN r.desde AND r.hasta
), agregado AS (
    SELECT v.tienda_key,
           COUNT_BIG(*) AS dias_con_ventas_registradas,
           SUM(v.ventas) AS ventas_totales,
           AVG(CONVERT(FLOAT,v.ventas)) AS ventas_promedio_diario,
           STDEV(CONVERT(FLOAT,v.ventas)) AS desviacion_ventas_diarias,
           SUM(v.ventas_filas_con_promocion) AS ventas_filas_con_promocion,
           AVG(CONVERT(FLOAT,v.productos_promocion)) AS promociones_promedio_diario,
           COUNT_BIG(x.transacciones) AS dias_con_transacciones,
           SUM(CONVERT(BIGINT,x.transacciones)) AS transacciones_totales,
           AVG(CONVERT(FLOAT,x.transacciones)) AS transacciones_promedio_diario,
           SUM(CASE WHEN x.transacciones IS NOT NULL THEN v.ventas ELSE 0 END) AS ventas_dias_con_transacciones
    FROM gold.vw_ventas_tienda AS v
    CROSS JOIN rango AS r
    LEFT JOIN gold.fact_transacciones AS x ON x.fecha_key = v.fecha_key AND x.tienda_key = v.tienda_key
    WHERE v.fecha BETWEEN r.desde AND r.hasta
    GROUP BY v.tienda_key
)
SELECT t.tienda_key, t.store_nbr, t.city, t.[state], t.[type], t.cluster AS cluster_original,
       r.desde AS periodo_desde, r.hasta AS periodo_hasta,
       c.dias_nacionales_observados, a.dias_con_ventas_registradas,
       a.dias_con_transacciones, a.ventas_totales, a.ventas_promedio_diario,
       a.desviacion_ventas_diarias,
       a.desviacion_ventas_diarias / NULLIF(a.ventas_promedio_diario,0) AS coef_variacion_ventas,
       CONVERT(FLOAT,a.ventas_filas_con_promocion) / NULLIF(CONVERT(FLOAT,a.ventas_totales),0) AS proporcion_ventas_filas_con_promocion,
       a.promociones_promedio_diario, a.transacciones_totales, a.transacciones_promedio_diario,
       CONVERT(FLOAT,a.ventas_dias_con_transacciones) / NULLIF(CONVERT(FLOAT,a.transacciones_totales),0) AS ventas_por_transaccion
FROM agregado AS a
JOIN gold.dim_tienda AS t ON t.tienda_key = a.tienda_key
CROSS JOIN rango AS r CROSS JOIN cobertura AS c;
GO
