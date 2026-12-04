/*
===============================================================================
Script 02 - Procedimiento de carga de Plata: silver.load_silver
===============================================================================
Proposito:
    ETL bronze -> silver. Por cada tabla:
      1) TRUNCATE de la tabla silver (re-ejecutable, nunca duplica).
      2) Clasifica cada fila de bronze: regla NULL = valida; si no, el nombre
         de la regla que la rechaza.
      3) Inserta las validas en silver y las rechazadas en etl.rechazos.
      4) Cifras de control en etl.log_carga: leidas = cargadas + rechazadas,
         y suma de la medida (sales, transactions) en origen y destino.

Reglas de calidad (todas activas; el perfilado midio 0 casos salvo que se indique):
  fav_stores        : TRIM; rechaza store_nbr nulo, atributos vacios, duplicado de store_nbr.
  fav_oil           : rechaza fecha nula y fecha duplicada; precio <= 0 pasa a NULL.
                      Los NULL (43) se conservan: no se imputan en Plata.
  fav_holidays_events: TRIM; transferred 'True'/'False' -> BIT (otro valor se rechaza);
                      rechaza atributos vacios y filas EXACTAMENTE duplicadas.
  fav_transactions  : rechaza nulos, transacciones <= 0, tienda inexistente
                      y duplicado (fecha, tienda).
  fav_train         : TRIM en family; rechaza nulos, ventas o promocion negativas,
                      tienda inexistente y duplicado (fecha, tienda, familia).

Parametros:
    @lote_id UNIQUEIDENTIFIER = NULL  (si es NULL se genera uno)

Ejemplo:  EXEC silver.load_silver;

Notas:
    - Orden de carga: stores primero (las demas validan contra ella).
    - Un error en una tabla no detiene las demas; al final se lanza THROW.
    - Si leidas <> cargadas + rechazadas, la tabla se marca como ERROR.
===============================================================================
*/

USE DW_StoreSales;
GO

CREATE OR ALTER PROCEDURE silver.load_silver
    @lote_id UNIQUEIDENTIFIER = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @orden       INT = 1;
    DECLARE @tabla       NVARCHAR(200);
    DECLARE @log_id      INT;
    DECLARE @inicio      DATETIME2(7);
    DECLARE @leidas      BIGINT;
    DECLARE @rech        BIGINT;
    DECLARE @carg        BIGINT;
    DECLARE @s_ori       DECIMAL(18,2);
    DECLARE @s_des       DECIMAL(18,2);
    DECLARE @errores     INT = 0;
    DECLARE @lote_inicio DATETIME2(7) = SYSDATETIME();

    IF @lote_id IS NULL SET @lote_id = NEWID();

    PRINT '================================================';
    PRINT 'CARGANDO LA CAPA PLATA (BRONCE -> PLATA)';
    PRINT '>> Lote : ' + CAST(@lote_id AS NVARCHAR(50));
    PRINT '================================================';

    WHILE @orden <= 5
    BEGIN
        SET @tabla = CASE @orden
                        WHEN 1 THEN N'silver.fav_stores'
                        WHEN 2 THEN N'silver.fav_oil'
                        WHEN 3 THEN N'silver.fav_holidays_events'
                        WHEN 4 THEN N'silver.fav_transactions'
                        WHEN 5 THEN N'silver.fav_train'
                     END;
        SET @log_id = NULL;
        SET @s_ori = NULL;
        SET @s_des = NULL;

        BEGIN TRY
            PRINT '>> [' + CAST(@orden AS NVARCHAR(2)) + '/5] ' + @tabla;

            SET @inicio = SYSDATETIME();
            INSERT INTO etl.log_carga (lote_id, capa, procedimiento, tabla_destino, inicio, estado)
            VALUES (@lote_id, N'silver', N'silver.load_silver', @tabla, @inicio, N'EN CURSO');
            SET @log_id = SCOPE_IDENTITY();

            /* ============================ 1) STORES ============================ */
            IF @orden = 1
            BEGIN
                TRUNCATE TABLE silver.fav_stores;
                SELECT @leidas = COUNT_BIG(*) FROM bronze.fav_stores;

                SELECT b.store_nbr, b.city, b.[state], b.[type], b.cluster,
                       CASE WHEN b.store_nbr IS NULL THEN N'store_nbr nulo'
                            WHEN b.city IS NULL OR b.[state] IS NULL
                                 OR b.[type] IS NULL OR b.cluster IS NULL THEN N'atributo vacio'
                            WHEN b.rn > 1 THEN N'duplicado store_nbr'
                       END AS regla
                INTO #v_stores
                FROM (SELECT store_nbr,
                             NULLIF(TRIM(city), N'')    AS city,
                             NULLIF(TRIM([state]), N'') AS [state],
                             NULLIF(TRIM([type]), N'')  AS [type],
                             cluster,
                             ROW_NUMBER() OVER (PARTITION BY store_nbr ORDER BY cluster) AS rn
                      FROM bronze.fav_stores) b;

                INSERT INTO silver.fav_stores (store_nbr, city, [state], [type], cluster)
                SELECT store_nbr, city, [state], [type], cluster
                FROM #v_stores WHERE regla IS NULL;
                SET @carg = @@ROWCOUNT;

                INSERT INTO etl.rechazos (lote_id, capa, tabla_origen, regla, clave_registro, detalle)
                SELECT @lote_id, N'silver', N'bronze.fav_stores', regla,
                       CAST(store_nbr AS NVARCHAR(200)),
                       CONCAT(N'city=', city, N'; state=', [state], N'; type=', [type], N'; cluster=', cluster)
                FROM #v_stores WHERE regla IS NOT NULL;
                SET @rech = @@ROWCOUNT;
            END

            /* ============================== 2) OIL ============================= */
            ELSE IF @orden = 2
            BEGIN
                TRUNCATE TABLE silver.fav_oil;
                SELECT @leidas = COUNT_BIG(*) FROM bronze.fav_oil;

                SELECT b.[date], b.precio,
                       CASE WHEN b.[date] IS NULL THEN N'fecha nula'
                            WHEN b.rn > 1 THEN N'duplicado fecha'
                       END AS regla
                INTO #v_oil
                FROM (SELECT [date],
                             CASE WHEN dcoilwtico <= 0 THEN NULL ELSE dcoilwtico END AS precio,
                             ROW_NUMBER() OVER (PARTITION BY [date]
                                                ORDER BY CASE WHEN dcoilwtico > 0 THEN 0 ELSE 1 END) AS rn
                      FROM bronze.fav_oil) b;

                INSERT INTO silver.fav_oil ([date], dcoilwtico)
                SELECT [date], precio FROM #v_oil WHERE regla IS NULL;
                SET @carg = @@ROWCOUNT;

                INSERT INTO etl.rechazos (lote_id, capa, tabla_origen, regla, clave_registro, detalle)
                SELECT @lote_id, N'silver', N'bronze.fav_oil', regla,
                       CONVERT(NVARCHAR(10), [date], 23), CONCAT(N'dcoilwtico=', precio)
                FROM #v_oil WHERE regla IS NOT NULL;
                SET @rech = @@ROWCOUNT;
            END

            /* ======================= 3) HOLIDAYS_EVENTS ======================== */
            ELSE IF @orden = 3
            BEGIN
                TRUNCATE TABLE silver.fav_holidays_events;
                SELECT @leidas = COUNT_BIG(*) FROM bronze.fav_holidays_events;

                SELECT b.[date], b.[type], b.locale, b.locale_name, b.[description], b.transferred,
                       CASE WHEN b.[date] IS NULL OR b.[type] IS NULL OR b.locale IS NULL
                                 OR b.locale_name IS NULL THEN N'atributo vacio'
                            WHEN b.transferred IS NULL THEN N'transferred invalido'
                            WHEN b.rn > 1 THEN N'duplicado exacto'
                       END AS regla
                INTO #v_hol
                FROM (SELECT [date],
                             NULLIF(TRIM([type]), N'')       AS [type],
                             NULLIF(TRIM(locale), N'')       AS locale,
                             NULLIF(TRIM(locale_name), N'')  AS locale_name,
                             ISNULL(TRIM([description]), N'') AS [description],
                             CASE UPPER(TRIM(transferred))
                                  WHEN N'TRUE'  THEN CAST(1 AS BIT)
                                  WHEN N'FALSE' THEN CAST(0 AS BIT)
                             END AS transferred,
                             ROW_NUMBER() OVER (PARTITION BY [date], TRIM([type]), TRIM(locale),
                                                       TRIM(locale_name), TRIM([description]),
                                                       UPPER(TRIM(transferred))
                                                ORDER BY (SELECT NULL)) AS rn
                      FROM bronze.fav_holidays_events) b;

                INSERT INTO silver.fav_holidays_events ([date], [type], locale, locale_name, [description], transferred)
                SELECT [date], [type], locale, locale_name, [description], transferred
                FROM #v_hol WHERE regla IS NULL;
                SET @carg = @@ROWCOUNT;

                INSERT INTO etl.rechazos (lote_id, capa, tabla_origen, regla, clave_registro, detalle)
                SELECT @lote_id, N'silver', N'bronze.fav_holidays_events', regla,
                       CONCAT(CONVERT(NVARCHAR(10), [date], 23), N'|', [type], N'|', locale_name),
                       CONCAT(N'description=', [description], N'; transferred=', transferred)
                FROM #v_hol WHERE regla IS NOT NULL;
                SET @rech = @@ROWCOUNT;
            END

            /* ======================== 4) TRANSACTIONS ========================== */
            ELSE IF @orden = 4
            BEGIN
                IF NOT EXISTS (SELECT 1 FROM silver.fav_stores)
                    THROW 50011, N'silver.fav_stores esta vacia: no se puede validar la tienda.', 1;

                TRUNCATE TABLE silver.fav_transactions;
                SELECT @leidas = COUNT_BIG(*),
                       @s_ori  = SUM(CAST(transactions AS DECIMAL(18,3)))
                FROM bronze.fav_transactions;

                SELECT b.[date], b.store_nbr, b.transactions,
                       CASE WHEN b.[date] IS NULL OR b.store_nbr IS NULL
                                 OR b.transactions IS NULL THEN N'valor nulo'
                            WHEN b.transactions <= 0 THEN N'transacciones no positivas'
                            WHEN NOT EXISTS (SELECT 1 FROM silver.fav_stores s
                                             WHERE s.store_nbr = b.store_nbr) THEN N'tienda inexistente'
                            WHEN b.rn > 1 THEN N'duplicado fecha-tienda'
                       END AS regla
                INTO #v_trx
                FROM (SELECT [date], store_nbr, transactions,
                             ROW_NUMBER() OVER (PARTITION BY [date], store_nbr
                                                ORDER BY CASE WHEN transactions > 0 THEN 0 ELSE 1 END,
                                                         transactions DESC) AS rn
                      FROM bronze.fav_transactions) b;

                INSERT INTO silver.fav_transactions ([date], store_nbr, transactions)
                SELECT [date], store_nbr, transactions FROM #v_trx WHERE regla IS NULL;
                SET @carg = @@ROWCOUNT;

                INSERT INTO etl.rechazos (lote_id, capa, tabla_origen, regla, clave_registro, detalle)
                SELECT @lote_id, N'silver', N'bronze.fav_transactions', regla,
                       CONCAT(CONVERT(NVARCHAR(10), [date], 23), N'|', store_nbr),
                       CONCAT(N'transactions=', transactions)
                FROM #v_trx WHERE regla IS NOT NULL;
                SET @rech = @@ROWCOUNT;

                SELECT @s_des = SUM(CAST(transactions AS DECIMAL(18,3))) FROM silver.fav_transactions;
            END

            /* ============================= 5) TRAIN ============================ */
            ELSE IF @orden = 5
            BEGIN
                IF NOT EXISTS (SELECT 1 FROM silver.fav_stores)
                    THROW 50011, N'silver.fav_stores esta vacia: no se puede validar la tienda.', 1;

                TRUNCATE TABLE silver.fav_train;
                SELECT @leidas = COUNT_BIG(*),
                       @s_ori  = SUM(CAST(sales AS DECIMAL(18,3)))
                FROM bronze.fav_train;

                SELECT b.id, b.[date], b.store_nbr, b.family, b.sales, b.onpromotion,
                       CASE WHEN b.id IS NULL OR b.[date] IS NULL OR b.store_nbr IS NULL
                                 OR b.family IS NULL OR b.sales IS NULL
                                 OR b.onpromotion IS NULL THEN N'valor nulo'
                            WHEN b.sales < 0 THEN N'ventas negativas'
                            WHEN b.onpromotion < 0 THEN N'promocion negativa'
                            WHEN NOT EXISTS (SELECT 1 FROM silver.fav_stores s
                                             WHERE s.store_nbr = b.store_nbr) THEN N'tienda inexistente'
                            WHEN b.rn > 1 THEN N'duplicado fecha-tienda-familia'
                       END AS regla
                INTO #v_train
                FROM (SELECT id, [date], store_nbr,
                             NULLIF(TRIM(family), N'') AS family, sales, onpromotion,
                             ROW_NUMBER() OVER (PARTITION BY [date], store_nbr, NULLIF(TRIM(family), N'')
                                                ORDER BY id) AS rn
                      FROM bronze.fav_train) b;

                INSERT INTO silver.fav_train (id, [date], store_nbr, family, sales, onpromotion)
                SELECT id, [date], store_nbr, family, sales, onpromotion
                FROM #v_train WHERE regla IS NULL;
                SET @carg = @@ROWCOUNT;

                INSERT INTO etl.rechazos (lote_id, capa, tabla_origen, regla, clave_registro, detalle)
                SELECT @lote_id, N'silver', N'bronze.fav_train', regla,
                       CAST(id AS NVARCHAR(200)),
                       CONCAT(N'date=', CONVERT(NVARCHAR(10), [date], 23), N'; store=', store_nbr,
                              N'; family=', family, N'; sales=', sales, N'; onpromotion=', onpromotion)
                FROM #v_train WHERE regla IS NOT NULL;
                SET @rech = @@ROWCOUNT;

                SELECT @s_des = SUM(CAST(sales AS DECIMAL(18,3))) FROM silver.fav_train;
            END

            /* Cifra de control: toda fila leida debe quedar cargada o rechazada */
            IF @leidas <> @carg + @rech
                THROW 50010, N'Control fallido: filas leidas <> cargadas + rechazadas.', 1;

            UPDATE etl.log_carga
            SET fin              = SYSDATETIME(),
                duracion_ms      = DATEDIFF(MILLISECOND, @inicio, SYSDATETIME()),
                filas_leidas     = @leidas,
                filas_rechazadas = @rech,
                filas_cargadas   = @carg,
                suma_origen      = @s_ori,
                suma_destino     = @s_des,
                estado           = N'OK'
            WHERE log_id = @log_id;

            PRINT '>>    Leidas: ' + CAST(@leidas AS NVARCHAR(20))
                  + ' | Cargadas: ' + CAST(@carg AS NVARCHAR(20))
                  + ' | Rechazadas: ' + CAST(@rech AS NVARCHAR(20));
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

    SELECT log_id, tabla_destino, filas_leidas, filas_rechazadas, filas_cargadas,
           suma_origen, suma_destino, duracion_ms, estado, mensaje
    FROM etl.log_carga
    WHERE lote_id = @lote_id
    ORDER BY log_id;

    IF @errores > 0
        THROW 50012, N'La carga de Plata termino con tablas en error. Revise etl.log_carga.', 1;
END;
GO