/* INF432 - DataMinds2 | Rol B | C4 - D3: estrategias promocionales.
   Pregunta: que familias registran mayor participacion de ventas en filas
   con al menos un producto promocionado? Se usa 2016, ultimo anio completo.
   No se mide venta individual promocionada, ingresos, ni impacto causal.
   Se evita 2013 por posible falta de registro de promociones.
*/
USE DW_StoreSales;
GO
SET NOCOUNT ON;
DECLARE @desde DATE='20160101', @hasta DATE='20161231';
;WITH resumen AS (
    SELECT v.familia_key,
           SUM(v.sales) AS ventas_totales,
           SUM(CASE WHEN v.onpromotion>0 THEN v.sales ELSE CONVERT(DECIMAL(18,3),0) END) AS ventas_filas_con_promocion,
           SUM(CASE WHEN v.onpromotion=0 THEN v.sales ELSE CONVERT(DECIMAL(18,3),0) END) AS ventas_filas_sin_promocion,
           COUNT_BIG(*) AS filas_observadas,
           SUM(CONVERT(BIGINT,CASE WHEN v.onpromotion>0 THEN 1 ELSE 0 END)) AS filas_con_promocion
    FROM gold.fact_ventas v
    JOIN gold.dim_fecha d ON d.fecha_key=v.fecha_key
    JOIN gold.dim_tienda t ON t.tienda_key=v.tienda_key
    WHERE d.fecha BETWEEN @desde AND @hasta AND d.fecha>=t.fecha_primera_venta
          AND v.tienda_key<>-1 AND v.familia_key<>-1
    GROUP BY v.familia_key
), indicadores AS (
    SELECT *, CONVERT(FLOAT,ventas_filas_con_promocion)/NULLIF(CONVERT(FLOAT,ventas_totales),0) AS proporcion
    FROM resumen
)
SELECT RANK() OVER(ORDER BY i.proporcion DESC) AS posicion,f.family,
       @desde AS periodo_desde,@hasta AS periodo_hasta,i.filas_observadas,i.filas_con_promocion,
       i.ventas_totales,i.ventas_filas_con_promocion,i.ventas_filas_sin_promocion,
       CONVERT(DECIMAL(9,2),100.0*i.proporcion) AS pct_ventas_filas_con_promocion
FROM indicadores i JOIN gold.dim_familia f ON f.familia_key=i.familia_key
ORDER BY posicion,f.family
OPTION (MAXDOP 1);
GO
