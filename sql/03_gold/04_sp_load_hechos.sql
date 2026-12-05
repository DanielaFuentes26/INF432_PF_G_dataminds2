/*
===============================================================================
Script 04 - Procedimiento de carga de hechos: gold.load_hechos
===============================================================================
Proposito:
    Carga las 4 tablas de hechos desde Plata, buscando las claves sustitutas
    en las dimensiones (lookup por clave de negocio). Por cada hecho:
      1) TRUNCATE (re-ejecutable, nunca duplica).
      2) INSERT ... SELECT con LEFT JOIN a las dimensiones; si no hay
         coincidencia la clave es -1 (miembro desconocido).
      3) Cifras de control en etl.log_carga: filas y sumas Plata = Oro.
         Si no cuadran, la tabla queda en ERROR.

Lookups:
    fecha     : dim_fecha.fecha = fecha de Plata
    tienda    : dim_tienda.store_nbr
    familia   : dim_familia.family
    promocion : 1 si onpromotion > 0, si no 0
    evento    : dim_evento por (type, locale, locale_name, description, transferred)

Parametros: @lote_id UNIQUEIDENTIFIER = NULL
Ejemplo   : EXEC gold.load_hechos;
Requiere  : dimensiones cargadas (EXEC gold.load_dimensiones).
===============================================================================
*/
USE DW_StoreSales;
GO

CREATE OR ALTER PROCEDURE gold.load_hechos
    @lote_id UNIQUEIDENTIFIER = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @orden       INT = 1;
    DECLARE @tabla       NVARCHAR(200);
    DECLARE @log_id      INT;
    DECLARE @inicio      DATETIME2(7);
    DECLARE @leidas      BIGINT;
    DECLARE @carg        BIGINT;
    DECLARE @desc        BIGINT;
    DECLARE @s_ori       DECIMAL(18,3);
    DECLARE @s_des       DECIMAL(18,3);
    DECLARE @desde       DATE;
    DECLARE @hasta       DATE;
    DECLARE @errores     INT = 0;
    DECLARE @lote_inicio DATETIME2(7) = SYSDATETIME();

    IF @lote_id IS NULL SET @lote_id = NEWID();

    IF NOT EXISTS (SELECT 1 FROM gold.dim_fecha   WHERE fecha_key  <> -1)
    OR NOT EXISTS (SELECT 1 FROM gold.dim_tienda  WHERE tienda_key <> -1)
    OR NOT EXISTS (SELECT 1 FROM gold.dim_familia WHERE familia_key <> -1)
    OR NOT EXISTS (SELECT 1 FROM gold.dim_evento  WHERE evento_key <> -1)
        THROW 50020, N'Dimensiones vacias: ejecute gold.load_dimensiones antes.', 1;

    PRINT '================================================';
    PRINT 'CARGANDO LOS HECHOS DE LA CAPA ORO (PLATA -> ORO)';
    PRINT '>> Lote : ' + CAST(@lote_id AS NVARCHAR(50));
    PRINT '================================================';

    WHILE @orden <= 4
    BEGIN
        SET @tabla = CASE @orden
                        WHEN 1 THEN N'gold.fact_petroleo'
                        WHEN 2 THEN N'gold.fact_eventos'
                        WHEN 3 THEN N'gold.fact_transacciones'
                        WHEN 4 THEN N'gold.fact_ventas'
                     END;
        SET @log_id = NULL;
        SET @desc = 0;

        BEGIN TRY
            PRINT '>> [' + CAST(@orden AS NVARCHAR(2)) + '/4] ' + @tabla;

            SET @inicio = SYSDATETIME();
            INSERT INTO etl.log_carga (lote_id, capa, procedimiento, tabla_destino, inicio, estado)
            VALUES (@lote_id, N'gold', N'gold.load_hechos', @tabla, @inicio, N'EN CURSO');
            SET @log_id = SCOPE_IDENTITY();

            /* ============================ 1) PETROLEO ============================ */
            IF @orden = 1
            BEGIN
                TRUNCATE TABLE gold.fact_petroleo;

                SELECT @desde = MIN([date]), @hasta = MAX([date]) FROM silver.fav_oil;
                IF @desde IS NULL THROW 50021, N'silver.fav_oil esta vacia.', 1;
                SET @leidas = DATEDIFF(DAY, @desde, @hasta) + 1;     -- un dia por fecha del rango
                SELECT @s_ori = SUM(CAST(dcoilwtico AS DECIMAL(18,3))) FROM silver.fav_oil;

                INSERT INTO gold.fact_petroleo (fecha_key, precio_cotizado, precio_ultimo_conocido, es_cotizado)
                SELECT d.fecha_key,
                       o.dcoilwtico,
                       p.dcoilwtico,
                       CASE WHEN o.dcoilwtico IS NOT NULL THEN 1 ELSE 0 END
                FROM gold.dim_fecha d
                LEFT JOIN silver.fav_oil o ON o.[date] = d.fecha
                OUTER APPLY (SELECT TOP (1) x.dcoilwtico
                             FROM silver.fav_oil x
                             WHERE x.[date] <= d.fecha AND x.dcoilwtico IS NOT NULL
                             ORDER BY x.[date] DESC) p
                WHERE d.fecha_key <> -1 AND d.fecha BETWEEN @desde AND @hasta;
                SET @carg = @@ROWCOUNT;

                SELECT @s_des = SUM(CAST(precio_cotizado AS DECIMAL(18,3))) FROM gold.fact_petroleo;

                IF (SELECT COUNT(*) FROM gold.fact_petroleo WHERE es_cotizado = 1)
                   <> (SELECT COUNT(*) FROM silver.fav_oil WHERE dcoilwtico IS NOT NULL)
                    THROW 50023, N'Control fallido: dias cotizados distintos entre Plata y Oro.', 1;
            END

            /* ============================= 2) EVENTOS ============================ */
            ELSE IF @orden = 2
            BEGIN
                TRUNCATE TABLE gold.fact_eventos;
                SELECT @leidas = COUNT_BIG(*), @s_ori = COUNT_BIG(*) FROM silver.fav_holidays_events;

                INSERT INTO gold.fact_eventos (fecha_key, evento_key, cantidad)
                SELECT ISNULL(df.fecha_key, -1), ISNULL(de.evento_key, -1), 1
                FROM silver.fav_holidays_events h
                LEFT JOIN gold.dim_fecha  df ON df.fecha = h.[date]
                LEFT JOIN gold.dim_evento de ON de.[type] = h.[type] AND de.locale = h.locale
                                            AND de.locale_name = h.locale_name
                                            AND de.[description] = h.[description]
                                            AND de.transferred = h.transferred;
                SET @carg = @@ROWCOUNT;

                SELECT @s_des = SUM(CAST(cantidad AS DECIMAL(18,3))) FROM gold.fact_eventos;
                SELECT @desc = COUNT_BIG(*) FROM gold.fact_eventos WHERE fecha_key = -1 OR evento_key = -1;
            END

            /* ========================== 3) TRANSACCIONES ========================= */
            ELSE IF @orden = 3
            BEGIN
                TRUNCATE TABLE gold.fact_transacciones;
                SELECT @leidas = COUNT_BIG(*), @s_ori = SUM(CAST(transactions AS DECIMAL(18,3)))
                FROM silver.fav_transactions;

                INSERT INTO gold.fact_transacciones (fecha_key, tienda_key, transacciones)
                SELECT ISNULL(df.fecha_key, -1), ISNULL(dt.tienda_key, -1), t.transactions
                FROM silver.fav_transactions t
                LEFT JOIN gold.dim_fecha  df ON df.fecha = t.[date]
                LEFT JOIN gold.dim_tienda dt ON dt.store_nbr = t.store_nbr;
                SET @carg = @@ROWCOUNT;

                SELECT @s_des = SUM(CAST(transacciones AS DECIMAL(18,3))) FROM gold.fact_transacciones;
                SELECT @desc = COUNT_BIG(*) FROM gold.fact_transacciones WHERE fecha_key = -1 OR tienda_key = -1;
            END

            /* ============================== 4) VENTAS ============================ */
            ELSE IF @orden = 4
            BEGIN
                TRUNCATE TABLE gold.fact_ventas;
                SELECT @leidas = COUNT_BIG(*), @s_ori = SUM(CAST(sales AS DECIMAL(18,3)))
                FROM silver.fav_train;

                INSERT INTO gold.fact_ventas (fecha_key, tienda_key, familia_key, promocion_key, sales, onpromotion)
                SELECT ISNULL(df.fecha_key, -1),
                       ISNULL(dt.tienda_key, -1),
                       ISNULL(dfa.familia_key, -1),
                       CASE WHEN t.onpromotion > 0 THEN 1 ELSE 0 END,
                       t.sales,
                       t.onpromotion
                FROM silver.fav_train t
                LEFT JOIN gold.dim_fecha   df  ON df.fecha = t.[date]
                LEFT JOIN gold.dim_tienda  dt  ON dt.store_nbr = t.store_nbr
                LEFT JOIN gold.dim_familia dfa ON dfa.family = t.family;
                SET @carg = @@ROWCOUNT;

                SELECT @s_des = SUM(CAST(sales AS DECIMAL(18,3))) FROM gold.fact_ventas;
                SELECT @desc = COUNT_BIG(*) FROM gold.fact_ventas
                WHERE fecha_key = -1 OR tienda_key = -1 OR familia_key = -1;
            END

            /* Cifras de control: filas y montos deben coincidir entre Plata y Oro */
            IF @leidas IS NULL OR @leidas = 0 OR @leidas <> @carg
                THROW 50024, N'Control fallido: filas de Plata distintas de filas cargadas en Oro.', 1;
            IF ISNULL(@s_ori, 0) <> ISNULL(@s_des, 0)
                THROW 50025, N'Control fallido: la suma de la medida difiere entre Plata y Oro.', 1;

            UPDATE etl.log_carga
            SET fin              = SYSDATETIME(),
                duracion_ms      = DATEDIFF(MILLISECOND, @inicio, SYSDATETIME()),
                filas_leidas     = @leidas,
                filas_rechazadas = 0,
                filas_cargadas   = @carg,
                suma_origen      = @s_ori,
                suma_destino     = @s_des,
                estado           = N'OK',
                mensaje          = CONCAT(N'Filas con clave desconocida (-1): ', @desc)
            WHERE log_id = @log_id;

            PRINT '>>    Leidas: ' + CAST(@leidas AS NVARCHAR(20))
                  + ' | Cargadas: ' + CAST(@carg AS NVARCHAR(20))
                  + ' | Con clave -1: ' + CAST(@desc AS NVARCHAR(20));
            PRINT '>> -------------';
        END TRY
        BEGIN CATCH
            IF XACT_STATE() = -1 ROLLBACK TRANSACTION;
            SET @errores = @errores + 1;

            UPDATE etl.log_carga
            SET fin         = SYSDATETIME(),
                duracion_ms = DATEDIFF(MILLISECOND, @inicio, SYSDATETIME()),
                estado      = N'ERROR',
                mensaje     = LEFT(N'Num ' + CAST(ERROR_NUMBER() AS NVARCHAR(20))
                                   + N': ' + ERROR_MESSAGE(), 1000)
            WHERE log_id = @log_id;

            PRINT '>>    !!! ERROR en ' + @tabla + ': ' + ERROR_MESSAGE();
            PRINT '>> -------------';
        END CATCH;

        SET @orden = @orden + 1;
    END;

    PRINT '';
    PRINT '>> Duracion total: '
          + CAST(DATEDIFF(MILLISECOND, @lote_inicio, SYSDATETIME()) AS NVARCHAR(20)) + ' ms';
    PRINT '>> Tablas con error: ' + CAST(@errores AS NVARCHAR(5));

    SELECT log_id, tabla_destino, filas_leidas, filas_cargadas, suma_origen, suma_destino,
           duracion_ms, estado, mensaje
    FROM etl.log_carga
    WHERE lote_id = @lote_id AND procedimiento = N'gold.load_hechos'
    ORDER BY log_id;

    IF @errores > 0
        THROW 50026, N'La carga de hechos termino con tablas en error. Revise etl.log_carga.', 1;
END;
GO