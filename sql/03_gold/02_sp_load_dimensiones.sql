/* INF432 - DataMinds2 | Rol B
   Carga de dimensiones desde Silver. SCD tipo 1: actualiza sin cambiar claves.
   Ejecutar despues de 01_ddl_dimensiones.sql. No elimina filas ni tablas.
   Las cifras registradas son miembros de negocio procesados, sin el -1.
*/
USE DW_StoreSales;
GO
CREATE OR ALTER PROCEDURE gold.load_dimensiones
    @lote_id UNIQUEIDENTIFIER = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET DATEFIRST 1;
    IF @lote_id IS NULL SET @lote_id = NEWID();
    DECLARE @inicio DATETIME2(7) = SYSDATETIME(), @desde DATE, @hasta DATE;
    DECLARE @identidad SYSNAME = NULL;
    DECLARE @propia BIT = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    DECLARE @nfecha BIGINT, @ntienda BIGINT, @nfamilia BIGINT, @nevento BIGINT;

    BEGIN TRY
        IF @propia = 1 BEGIN TRANSACTION;
        IF NOT EXISTS (SELECT 1 FROM silver.fav_train)
            THROW 50001, 'Silver fav_train esta vacia.', 1;

        -- Calendario: anos completos que cubren todas las fuentes fechadas.
        SELECT @desde = DATEFROMPARTS(YEAR(MIN(fecha)),1,1),
               @hasta = DATEFROMPARTS(YEAR(MAX(fecha)),12,31)
        FROM (
            SELECT MIN([date]) AS fecha FROM silver.fav_train UNION ALL
            SELECT MAX([date]) FROM silver.fav_train UNION ALL
            SELECT MIN([date]) FROM silver.fav_oil UNION ALL
            SELECT MAX([date]) FROM silver.fav_oil UNION ALL
            SELECT MIN([date]) FROM silver.fav_holidays_events UNION ALL
            SELECT MAX([date]) FROM silver.fav_holidays_events UNION ALL
            SELECT MIN([date]) FROM silver.fav_transactions UNION ALL
            SELECT MAX([date]) FROM silver.fav_transactions
        ) AS limites;

        -- Miembros desconocidos. Las claves de negocio reales no usan -1.
        IF NOT EXISTS (SELECT 1 FROM gold.dim_fecha WHERE fecha_key = -1)
            INSERT gold.dim_fecha(fecha_key) VALUES(-1);
        IF NOT EXISTS (SELECT 1 FROM gold.dim_promocion WHERE promocion_key = -1)
            INSERT gold.dim_promocion(promocion_key,tiene_promocion,descripcion)
            VALUES(-1,NULL,N'Desconocido');
        IF NOT EXISTS (SELECT 1 FROM gold.dim_tienda WHERE tienda_key = -1)
        BEGIN
            SET IDENTITY_INSERT gold.dim_tienda ON;
            SET @identidad = 'tienda';
            INSERT gold.dim_tienda(tienda_key,store_nbr,city,[state],[type],cluster)
            VALUES(-1,-1,N'Desconocido',N'Desconocido',N'?',-1);
            SET IDENTITY_INSERT gold.dim_tienda OFF;
            SET @identidad = NULL;
        END;
        IF NOT EXISTS (SELECT 1 FROM gold.dim_familia WHERE familia_key = -1)
        BEGIN
            SET IDENTITY_INSERT gold.dim_familia ON;
            SET @identidad = 'familia';
            INSERT gold.dim_familia(familia_key,family) VALUES(-1,N'Desconocido');
            SET IDENTITY_INSERT gold.dim_familia OFF;
            SET @identidad = NULL;
        END;
        IF NOT EXISTS (SELECT 1 FROM gold.dim_evento WHERE evento_key = -1)
        BEGIN
            SET IDENTITY_INSERT gold.dim_evento ON;
            SET @identidad = 'evento';
            INSERT gold.dim_evento(evento_key,[type],locale,locale_name,[description],transferred)
            VALUES(-1,N'Desconocido',N'Desconocido',N'Desconocido',N'Desconocido',0);
            SET IDENTITY_INSERT gold.dim_evento OFF;
            SET @identidad = NULL;
        END;

        -- Fecha: un registro por dia, incluso dias sin filas de ventas.
        -- Petroleo: ultimo valor conocido hasta la fecha; NULL si no existe.
        -- No se usan cotizaciones futuras para imputar el pasado.
        SELECT DISTINCT [date] INTO #dias_ventas FROM silver.fav_train;
        CREATE UNIQUE CLUSTERED INDEX IX_dias ON #dias_ventas([date]);
        ;WITH calendario AS (
            SELECT @desde AS fecha
            UNION ALL
            SELECT DATEADD(DAY,1,fecha) FROM calendario WHERE fecha < @hasta
        )
        SELECT CONVERT(INT,CONVERT(CHAR(8),c.fecha,112)) AS fecha_key,
               c.fecha, YEAR(c.fecha) AS anio,
               CASE WHEN MONTH(c.fecha)<=6 THEN 1 ELSE 2 END AS semestre,
               DATEPART(QUARTER,c.fecha) AS trimestre, MONTH(c.fecha) AS mes,
               CHOOSE(MONTH(c.fecha),N'Enero',N'Febrero',N'Marzo',N'Abril',N'Mayo',N'Junio',N'Julio',N'Agosto',N'Septiembre',N'Octubre',N'Noviembre',N'Diciembre') AS nombre_mes,
               DATEPART(ISO_WEEK,c.fecha) AS semana_iso,
               DATEADD(DAY,1-DATEPART(WEEKDAY,c.fecha),c.fecha) AS inicio_semana,
               DAY(c.fecha) AS dia, DATEPART(WEEKDAY,c.fecha) AS dia_semana,
               CHOOSE(DATEPART(WEEKDAY,c.fecha),N'Lunes',N'Martes',N'Miercoles',N'Jueves',N'Viernes',N'Sabado',N'Domingo') AS nombre_dia,
               CONVERT(BIT,CASE WHEN DATEPART(WEEKDAY,c.fecha)>=6 THEN 1 ELSE 0 END) AS es_fin_semana,
               CONVERT(BIT,CASE WHEN v.[date] IS NULL THEN 0 ELSE 1 END) AS tiene_datos_ventas,
               p.dcoilwtico AS precio_petroleo,
               CONVERT(BIT,CASE WHEN EXISTS (
                   SELECT 1 FROM silver.fav_holidays_events h
                   WHERE h.[date]=c.fecha AND h.transferred=0
                   AND UPPER(h.locale)=N'NATIONAL'
                   AND UPPER(h.[type]) IN (N'HOLIDAY',N'TRANSFER',N'ADDITIONAL',N'BRIDGE')
               ) THEN 1 ELSE 0 END) AS es_feriado_nacional
        INTO #fecha
        FROM calendario c
        LEFT JOIN #dias_ventas v ON v.[date]=c.fecha
        OUTER APPLY (SELECT TOP (1) o.dcoilwtico FROM silver.fav_oil o
                     WHERE o.[date]<=c.fecha AND o.dcoilwtico IS NOT NULL ORDER BY o.[date] DESC) p
        OPTION (MAXRECURSION 0);
        SELECT @nfecha=COUNT_BIG(*) FROM #fecha;
        UPDATE d SET d.fecha=s.fecha,d.anio=s.anio,d.semestre=s.semestre,d.trimestre=s.trimestre,
            d.mes=s.mes,d.nombre_mes=s.nombre_mes,d.semana_iso=s.semana_iso,d.inicio_semana=s.inicio_semana,
            d.dia=s.dia,d.dia_semana=s.dia_semana,d.nombre_dia=s.nombre_dia,d.es_fin_semana=s.es_fin_semana,
            d.tiene_datos_ventas=s.tiene_datos_ventas,d.precio_petroleo=s.precio_petroleo,d.es_feriado_nacional=s.es_feriado_nacional
        FROM gold.dim_fecha d JOIN #fecha s ON s.fecha_key=d.fecha_key;
        INSERT gold.dim_fecha(fecha_key,fecha,anio,semestre,trimestre,mes,nombre_mes,semana_iso,inicio_semana,dia,dia_semana,nombre_dia,es_fin_semana,tiene_datos_ventas,precio_petroleo,es_feriado_nacional)
        SELECT s.fecha_key,s.fecha,s.anio,s.semestre,s.trimestre,s.mes,s.nombre_mes,s.semana_iso,s.inicio_semana,s.dia,s.dia_semana,s.nombre_dia,s.es_fin_semana,s.tiene_datos_ventas,s.precio_petroleo,s.es_feriado_nacional
        FROM #fecha s WHERE NOT EXISTS(SELECT 1 FROM gold.dim_fecha d WHERE d.fecha_key=s.fecha_key);

        -- Tienda: primera venta positiva, no fecha de apertura confirmada.
        SELECT t.store_nbr,t.city,t.[state],t.[type],t.cluster,v.fecha_primera_venta
        INTO #tienda FROM silver.fav_stores t
        LEFT JOIN (SELECT store_nbr,MIN([date]) AS fecha_primera_venta
                   FROM silver.fav_train WHERE sales>0 GROUP BY store_nbr) v
          ON v.store_nbr=t.store_nbr;
        SELECT @ntienda=COUNT_BIG(*) FROM #tienda;
        UPDATE d SET d.city=s.city,d.[state]=s.[state],d.[type]=s.[type],d.cluster=s.cluster,
                     d.fecha_primera_venta=s.fecha_primera_venta
        FROM gold.dim_tienda d JOIN #tienda s ON d.store_nbr=s.store_nbr;
        INSERT gold.dim_tienda(store_nbr,city,[state],[type],cluster,fecha_primera_venta)
        SELECT s.store_nbr,s.city,s.[state],s.[type],s.cluster,s.fecha_primera_venta FROM #tienda s
        WHERE NOT EXISTS(SELECT 1 FROM gold.dim_tienda d WHERE d.store_nbr=s.store_nbr);

        -- Familia: un miembro por familia, no por SKU.
        SELECT DISTINCT family INTO #familia FROM silver.fav_train;
        SELECT @nfamilia=COUNT_BIG(*) FROM #familia;
        INSERT gold.dim_familia(family)
        SELECT s.family FROM #familia s WHERE NOT EXISTS(SELECT 1 FROM gold.dim_familia d WHERE d.family=s.family);

        -- Promocion: 0 = sin productos promocionados; 1 = al menos uno.
        UPDATE gold.dim_promocion SET descripcion=N'Sin promocion' WHERE promocion_key=0;
        UPDATE gold.dim_promocion SET descripcion=N'Con promocion' WHERE promocion_key=1;
        IF NOT EXISTS(SELECT 1 FROM gold.dim_promocion WHERE promocion_key=0)
            INSERT gold.dim_promocion(promocion_key,tiene_promocion,descripcion) VALUES(0,0,N'Sin promocion');
        IF NOT EXISTS(SELECT 1 FROM gold.dim_promocion WHERE promocion_key=1)
            INSERT gold.dim_promocion(promocion_key,tiene_promocion,descripcion) VALUES(1,1,N'Con promocion');

        -- Evento: identidad por atributos; fecha pertenece al hecho de eventos.
        SELECT DISTINCT [type],locale,locale_name,[description],transferred INTO #evento
        FROM silver.fav_holidays_events;
        SELECT @nevento=COUNT_BIG(*) FROM #evento;
        INSERT gold.dim_evento([type],locale,locale_name,[description],transferred)
        SELECT s.[type],s.locale,s.locale_name,s.[description],s.transferred FROM #evento s
        WHERE NOT EXISTS(SELECT 1 FROM gold.dim_evento d WHERE d.[type]=s.[type]
            AND d.locale=s.locale AND d.locale_name=s.locale_name AND d.[description]=s.[description]
            AND d.transferred=s.transferred);

        -- Log: entradas dimensionales ya deduplicadas, excluyendo desconocidos.
        INSERT etl.log_carga(lote_id,capa,procedimiento,tabla_destino,inicio,fin,duracion_ms,filas_leidas,filas_rechazadas,filas_cargadas,estado,mensaje)
        SELECT @lote_id,N'gold',N'gold.load_dimensiones',x.tabla,@inicio,SYSDATETIME(),DATEDIFF(MILLISECOND,@inicio,SYSDATETIME()),x.n,0,x.n,N'OK',N'Miembros de negocio procesados; incluye existentes; excluye -1.'
        FROM (VALUES(N'gold.dim_fecha',@nfecha),(N'gold.dim_tienda',@ntienda),(N'gold.dim_familia',@nfamilia),(N'gold.dim_promocion',CONVERT(BIGINT,2)),(N'gold.dim_evento',@nevento)) x(tabla,n);
        IF @propia=1 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @identidad='tienda' SET IDENTITY_INSERT gold.dim_tienda OFF;
        IF @identidad='familia' SET IDENTITY_INSERT gold.dim_familia OFF;
        IF @identidad='evento' SET IDENTITY_INSERT gold.dim_evento OFF;
        IF @propia=1 AND XACT_STATE()<>0 ROLLBACK TRANSACTION;
        IF @propia=1
            INSERT etl.log_carga(lote_id,capa,procedimiento,tabla_destino,inicio,fin,estado,mensaje)
            VALUES(@lote_id,N'gold',N'gold.load_dimensiones',N'dimensiones',@inicio,SYSDATETIME(),N'ERROR',LEFT(ERROR_MESSAGE(),1000));
        THROW;
    END CATCH;
END;
GO
