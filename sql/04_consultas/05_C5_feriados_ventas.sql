/* INF432 - DataMinds2 | Rol B | C5 - D1: planificacion de abastecimiento.
   Pregunta: como cambia el volumen diario observado por tienda en dias con
   feriado aplicable frente a dias sin feriado aplicable?
   Periodo comun de tiendas; 1 fila por fecha-tienda. No es efecto causal.
   No incluye dias sin observacion. Sin feriado no significa sin otros eventos.
   Materializa las vistas por separado para reducir la memoria de la union.
*/
USE DW_StoreSales;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @desde DATE, @hasta_key INT;
SELECT @desde=MAX(fecha_primera_venta) FROM gold.dim_tienda WHERE tienda_key<>-1;
SELECT @hasta_key=MAX(fecha_key) FROM gold.fact_ventas WHERE fecha_key<>-1;
IF @desde IS NULL OR @hasta_key IS NULL THROW 51050, 'Periodo comun no disponible.', 1;
RAISERROR(N'Materializando ventas por tienda...',0,1) WITH NOWAIT;
SELECT fecha_key,tienda_key,ventas INTO #ventas_c5
FROM gold.vw_ventas_tienda WHERE fecha>=@desde AND fecha_key<=@hasta_key
OPTION (MAXDOP 1);
CREATE UNIQUE CLUSTERED INDEX IX_ventas_c5 ON #ventas_c5(fecha_key,tienda_key);
RAISERROR(N'Materializando feriados por tienda...',0,1) WITH NOWAIT;
SELECT fecha_key,tienda_key,es_feriado_aplicable INTO #eventos_c5
FROM gold.vw_eventos_tienda WHERE fecha>=@desde AND fecha_key<=@hasta_key
OPTION (MAXDOP 1);
CREATE UNIQUE CLUSTERED INDEX IX_eventos_c5 ON #eventos_c5(fecha_key,tienda_key);
IF EXISTS(SELECT fecha_key,tienda_key FROM #ventas_c5 EXCEPT SELECT fecha_key,tienda_key FROM #eventos_c5)
OR EXISTS(SELECT fecha_key,tienda_key FROM #eventos_c5 EXCEPT SELECT fecha_key,tienda_key FROM #ventas_c5)
    THROW 51051,'Las claves fecha-tienda no coinciden.',1;
RAISERROR(N'Comparando promedios observados...',0,1) WITH NOWAIT;
;WITH resumen AS (
    SELECT v.tienda_key,
           COUNT_BIG(CASE WHEN e.es_feriado_aplicable=1 THEN 1 END) AS dias_feriado,
           COUNT_BIG(CASE WHEN e.es_feriado_aplicable=0 THEN 1 END) AS dias_sin_feriado,
           AVG(CASE WHEN e.es_feriado_aplicable=1 THEN CONVERT(FLOAT,v.ventas) END) AS promedio_feriado,
           AVG(CASE WHEN e.es_feriado_aplicable=0 THEN CONVERT(FLOAT,v.ventas) END) AS promedio_sin_feriado
    FROM #ventas_c5 v JOIN #eventos_c5 e ON e.fecha_key=v.fecha_key AND e.tienda_key=v.tienda_key
    GROUP BY v.tienda_key
)
SELECT t.store_nbr,t.city,t.[state],@desde AS periodo_desde,
       CONVERT(DATE,CONVERT(CHAR(8),@hasta_key),112) AS periodo_hasta,
       r.dias_feriado,r.dias_sin_feriado,
       CONVERT(DECIMAL(28,3),r.promedio_feriado) AS ventas_promedio_feriado,
       CONVERT(DECIMAL(28,3),r.promedio_sin_feriado) AS ventas_promedio_sin_feriado,
       CONVERT(DECIMAL(18,2),100.0*(r.promedio_feriado-r.promedio_sin_feriado)/NULLIF(r.promedio_sin_feriado,0)) AS variacion_pct
FROM resumen r JOIN gold.dim_tienda t ON t.tienda_key=r.tienda_key
ORDER BY variacion_pct DESC,t.store_nbr
OPTION (MAXDOP 1);
DROP TABLE #eventos_c5;
DROP TABLE #ventas_c5;
GO
