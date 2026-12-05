/* INF432 - DataMinds2 | Rol B | C3 - D2: segmentacion de tiendas.
   Pregunta: que tiendas tienen mayor volumen promedio diario en el periodo comun?
   sales agrega unidades/kg, no ingresos. RANK conserva empates.
   Periodo comun: ultima primera venta positiva hasta ultima fecha de ventas.
*/
USE DW_StoreSales;
GO
SET NOCOUNT ON;
DECLARE @desde DATE, @hasta_key INT;
SELECT @desde=MAX(fecha_primera_venta) FROM gold.dim_tienda WHERE tienda_key<>-1;
SELECT @hasta_key=MAX(fecha_key) FROM gold.fact_ventas WHERE fecha_key<>-1;
IF @desde IS NULL OR @hasta_key IS NULL THROW 51030, 'Periodo comun no disponible.', 1;

;WITH resumen AS (
    SELECT v.tienda_key, v.store_nbr, COUNT_BIG(*) AS dias_observados,
           SUM(v.ventas) AS ventas_totales,
           AVG(CONVERT(DECIMAL(28,6),v.ventas)) AS ventas_promedio_diario
    FROM gold.vw_ventas_tienda v
    WHERE v.fecha>=@desde AND v.fecha_key<=@hasta_key
    GROUP BY v.tienda_key,v.store_nbr
), posiciones AS (
    SELECT *, RANK() OVER(ORDER BY ventas_promedio_diario DESC) AS posicion
    FROM resumen
)
SELECT p.posicion,p.store_nbr,t.city,t.[state],t.[type],@desde AS periodo_desde,
       CONVERT(DATE,CONVERT(CHAR(8),@hasta_key),112) AS periodo_hasta,
       p.dias_observados,p.ventas_totales,
       CONVERT(DECIMAL(28,3),p.ventas_promedio_diario) AS ventas_promedio_diario
FROM posiciones p JOIN gold.dim_tienda t ON t.tienda_key=p.tienda_key
ORDER BY p.posicion,p.store_nbr
OPTION (MAXDOP 1);
GO
