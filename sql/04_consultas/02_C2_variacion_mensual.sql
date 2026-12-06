/* INF432 - DataMinds2 | Rol C | C2 - D1: variacion mensual de ventas (LAG).
   Pregunta: cuanto cambian las ventas de un mes a otro y frente al mismo mes del anio anterior?
   Meses completos 2013-01 a 2017-07. Incluye aperturas de tiendas. sales mide unidades o kg.
*/
USE DW_StoreSales;
GO
SET NOCOUNT ON;
;WITH mensual AS (
    SELECT d.anio, d.mes, SUM(v.sales) AS ventas
    FROM gold.fact_ventas v
    JOIN gold.dim_fecha d ON d.fecha_key = v.fecha_key
    WHERE v.fecha_key<>-1 AND v.tienda_key<>-1 AND v.familia_key<>-1
      AND d.fecha BETWEEN '2013-01-01' AND '2017-07-31'
    GROUP BY d.anio, d.mes
), con_lag AS (
    SELECT anio, mes, ventas,
           LAG(ventas, 1)  OVER (ORDER BY anio, mes) AS ventas_mes_anterior,
           LAG(ventas, 12) OVER (ORDER BY anio, mes) AS ventas_mismo_mes_anio_anterior
    FROM mensual
)
SELECT anio, mes,
       CONVERT(DECIMAL(18,2), ventas) AS ventas,
       CONVERT(DECIMAL(9,2), 100.0*(ventas-ventas_mes_anterior)/NULLIF(ventas_mes_anterior,0)) AS var_pct_mes_anterior,
       CONVERT(DECIMAL(9,2), 100.0*(ventas-ventas_mismo_mes_anio_anterior)/NULLIF(ventas_mismo_mes_anio_anterior,0)) AS var_pct_anio_anterior
FROM con_lag
ORDER BY anio, mes
OPTION (MAXDOP 1);
GO
