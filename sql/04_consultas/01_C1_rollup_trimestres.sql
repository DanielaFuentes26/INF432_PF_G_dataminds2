/* INF432 - DataMinds2 | Rol C | C1 - D1: ventas por anio y trimestre con subtotales (ROLLUP).
   Pregunta: en que trimestres se vende mas, para planificar abastecimiento?
   Solo anios completos 2013-2016. sales mide unidades o kg, no ingresos.
*/
USE DW_StoreSales;
GO
SET NOCOUNT ON;
SELECT d.anio,
       d.trimestre,
       CASE WHEN GROUPING(d.anio)=1 THEN 'Total general'
            WHEN GROUPING(d.trimestre)=1 THEN 'Subtotal anio'
            ELSE 'Trimestre' END AS nivel,
       SUM(v.sales) AS ventas
FROM gold.fact_ventas v
JOIN gold.dim_fecha d ON d.fecha_key = v.fecha_key
WHERE v.fecha_key<>-1 AND v.tienda_key<>-1 AND v.familia_key<>-1
  AND d.fecha BETWEEN '2013-01-01' AND '2016-12-31'
GROUP BY ROLLUP(d.anio, d.trimestre)
ORDER BY d.anio, d.trimestre
OPTION (MAXDOP 1);
GO
