/* INF432 - DataMinds2 | Rol B
   Verificacion de vistas sobre Oro, revision para SQL Server Express.
   Materializa cada resultado una vez en tablas temporales de sesion.
   No modifica tablas permanentes ni reejecuta cargas.
*/
USE DW_StoreSales;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;

RAISERROR(N'[1/6] Materializando ventas por tienda...',10,1) WITH NOWAIT;
SELECT fecha_key, tienda_key, ventas
INTO #ventas_tienda
FROM gold.vw_ventas_tienda
OPTION (MAXDOP 1);
CREATE UNIQUE CLUSTERED INDEX IX_verif_tienda ON #ventas_tienda(fecha_key, tienda_key);

RAISERROR(N'[2/6] Conciliando ventas por dia y familia...',10,1) WITH NOWAIT;
DECLARE @original DECIMAL(28,3), @activas DECIMAL(28,3),
        @excluidas DECIMAL(28,3), @diarias DECIMAL(28,3), @familias DECIMAL(28,3);
SELECT @original=SUM(sales) FROM gold.fact_ventas OPTION (MAXDOP 1);
SELECT @activas=SUM(ventas) FROM #ventas_tienda;
SELECT @excluidas=COALESCE(SUM(v.sales),0)
FROM gold.fact_ventas v
JOIN gold.dim_fecha f ON f.fecha_key=v.fecha_key
JOIN gold.dim_tienda t ON t.tienda_key=v.tienda_key
WHERE v.fecha_key=-1 OR v.tienda_key=-1 OR v.familia_key=-1
   OR t.fecha_primera_venta IS NULL OR f.fecha IS NULL OR f.fecha<t.fecha_primera_venta
OPTION (MAXDOP 1);
SELECT fecha_key, fecha, ventas INTO #diarias
FROM gold.vw_ventas_diarias OPTION (MAXDOP 1);
SELECT @diarias=SUM(ventas) FROM #diarias;
SELECT @familias=SUM(ventas) FROM gold.vw_ventas_familia OPTION (MAXDOP 1);
SELECT @original AS ventas_hecho, @activas AS ventas_activas,
       @excluidas AS ventas_excluidas, @original-@activas-@excluidas AS diferencia;
IF @original IS NULL OR @activas IS NULL OR @original-@activas-@excluidas<>0
    THROW 50100,'Conciliacion de ventas de las vistas incorrecta.',1;
IF @diarias IS NULL OR @familias IS NULL OR @diarias<>@activas OR @familias<>@activas
    THROW 50101,'Ventas por dia o familia no concilian.',1;

RAISERROR(N'[3/6] Materializando eventos por tienda...',10,1) WITH NOWAIT;
SELECT fecha_key, tienda_key INTO #eventos_tienda
FROM gold.vw_eventos_tienda OPTION (MAXDOP 1);
IF EXISTS (SELECT fecha_key,tienda_key FROM #eventos_tienda GROUP BY fecha_key,tienda_key HAVING COUNT_BIG(*)<>1)
    THROW 50105,'Eventos duplicados por fecha y tienda.',1;
CREATE UNIQUE CLUSTERED INDEX IX_verif_eventos ON #eventos_tienda(fecha_key, tienda_key);

RAISERROR(N'[4/6] Verificando union de ventas y eventos temporales...',10,1) WITH NOWAIT;
DECLARE @filas_tienda BIGINT, @filas_eventos BIGINT, @filas_union BIGINT,
        @ventas_union DECIMAL(28,3);
SELECT @filas_tienda=COUNT_BIG(*) FROM #ventas_tienda;
SELECT @filas_eventos=COUNT_BIG(*) FROM #eventos_tienda;
SELECT @filas_union=COUNT_BIG(*), @ventas_union=SUM(v.ventas)
FROM #ventas_tienda v
JOIN #eventos_tienda e ON e.fecha_key=v.fecha_key AND e.tienda_key=v.tienda_key
OPTION (MAXDOP 1, MERGE JOIN);
SELECT @filas_tienda AS filas_tienda, @filas_eventos AS filas_eventos_tienda,
       @filas_union AS filas_union, @activas AS ventas_antes_union,
       @ventas_union AS ventas_despues_union;
IF @filas_tienda<>@filas_eventos OR @filas_union<>@filas_tienda
   OR @ventas_union IS NULL OR @ventas_union<>@activas
    THROW 50104,'Union de eventos altera la granularidad o las ventas.',1;
DROP TABLE #eventos_tienda, #ventas_tienda, #diarias;

RAISERROR(N'[5/6] Verificando serie temporal...',10,1) WITH NOWAIT;
SELECT ds,y,observado INTO #forecast FROM gold.vw_mineria_forecast OPTION (MAXDOP 1);
SELECT MIN(ds) AS desde, MAX(ds) AS hasta, COUNT_BIG(*) AS dias_calendario,
       SUM(CONVERT(INT,observado)) AS dias_observados,
       SUM(CASE WHEN observado=0 THEN 1 ELSE 0 END) AS dias_sin_registro
FROM #forecast;
SELECT ds AS fecha_sin_registro, y FROM #forecast WHERE observado=0 ORDER BY ds;
IF NOT EXISTS (SELECT 1 FROM #forecast)
    THROW 50108,'Serie temporal vacia.',1;
IF EXISTS (SELECT 1 FROM #forecast WHERE observado IS NULL OR (observado=0 AND y IS NOT NULL) OR (observado=1 AND y IS NULL))
    THROW 50102,'Marca de observacion inconsistente.',1;
IF EXISTS (SELECT ds FROM #forecast GROUP BY ds HAVING COUNT_BIG(*)<>1)
    THROW 50103,'Fechas duplicadas en serie temporal.',1;
IF (SELECT SUM(y) FROM #forecast) IS NULL OR (SELECT SUM(y) FROM #forecast)<>@activas
    THROW 50109,'Serie temporal no concilia con ventas activas.',1;
DROP TABLE #forecast;

RAISERROR(N'[6/6] Verificando segmentacion de tiendas...',10,1) WITH NOWAIT;
SELECT tienda_key,store_nbr,periodo_desde,periodo_hasta,dias_nacionales_observados,
       dias_con_ventas_registradas,dias_con_transacciones,ventas_promedio_diario,
       transacciones_promedio_diario
INTO #clustering FROM gold.vw_mineria_clustering OPTION (MAXDOP 1);
SELECT COUNT_BIG(*) AS tiendas, MIN(periodo_desde) AS desde, MAX(periodo_hasta) AS hasta,
       MIN(dias_nacionales_observados) AS dias_periodo,
       MIN(dias_con_ventas_registradas) AS min_dias_ventas,
       MAX(dias_con_ventas_registradas) AS max_dias_ventas,
       MIN(dias_con_transacciones) AS min_dias_transacciones,
       MAX(dias_con_transacciones) AS max_dias_transacciones
FROM #clustering;
SELECT store_nbr,dias_con_ventas_registradas,dias_con_transacciones,
       dias_nacionales_observados,ventas_promedio_diario,transacciones_promedio_diario
FROM #clustering
WHERE dias_con_ventas_registradas<>dias_nacionales_observados
   OR dias_con_transacciones<>dias_con_ventas_registradas
ORDER BY store_nbr;
IF (SELECT COUNT_BIG(*) FROM #clustering)<>(SELECT COUNT_BIG(*) FROM gold.dim_tienda WHERE tienda_key<>-1)
    THROW 50106,'No todas las tiendas tienen registros en el periodo comun.',1;
IF EXISTS (SELECT tienda_key FROM #clustering GROUP BY tienda_key HAVING COUNT_BIG(*)<>1)
    THROW 50107,'Tiendas duplicadas en la vista de clustering.',1;
DROP TABLE #clustering;
SELECT 'OK' AS resultado, 'Controles de vistas de mineria' AS detalle;
GO
