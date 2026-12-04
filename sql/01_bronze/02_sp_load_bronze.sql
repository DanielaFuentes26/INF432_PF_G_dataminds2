/*
===============================================================================
Script 02 - Procedimiento de carga de Bronce: bronze.load_bronze
===============================================================================
Proposito:
    Carga los 5 CSV en las tablas bronze. Por cada tabla:
      1) Valida que el archivo exista (antes de vaciar la tabla).
      2) TRUNCATE TABLE (re-ejecutable: nunca duplica filas).
      3) BULK INSERT.
      4) Registra en etl.log_carga: filas, duracion y suma de control.

Parametros:
    @ruta_datos  NVARCHAR(500) = NULL
        Carpeta que contiene los CSV (la ruta se resuelve en el SERVIDOR SQL).
        Si es NULL se usa la ruta por defecto de la constante @ruta_defecto.
    @lote_id     UNIQUEIDENTIFIER = NULL
        Identificador de la corrida. Si es NULL se genera uno. ejecutar_todo.sql
        pasa el mismo lote a las tres capas para agrupar la bitacora.

Ejemplos:
    EXEC bronze.load_bronze;
    EXEC bronze.load_bronze @ruta_datos = N'D:\datos\raw\';

Notas tecnicas:
    - BULK INSERT exige una ruta literal: se arma con SQL dinamico.
    - MAXERRORS = 0: ante cualquier valor que no convierta, la tabla falla
      y se ve el error (no se descartan filas en silencio).
    - KEEPNULLS: los campos vacios quedan como NULL.
    - Un error en una tabla no detiene las demas; al final se lanza THROW
      si hubo alguna con error.
    - Permisos: sysadmin o bulkadmin, e INSERT sobre bronze.

ADVERTENCIA: cada ejecucion vacia las tablas bronze antes de cargarlas.
===============================================================================
*/

USE DW_StoreSales;
GO

CREATE OR ALTER PROCEDURE bronze.load_bronze
    @ruta_datos NVARCHAR(500)     = NULL,
    @lote_id    UNIQUEIDENTIFIER  = NULL
AS
BEGIN
    SET NOCOUNT ON;

    /* >>> CAMBIAR si los CSV estan en otra carpeta <<< */
    DECLARE @ruta_defecto NVARCHAR(500) = N'C:\INF432_PF_G_dataminds2\data\raw\';

    DECLARE @orden        INT = 1;
    DECLARE @tabla        NVARCHAR(200);
    DECLARE @archivo      NVARCHAR(200);
    DECLARE @col_suma     NVARCHAR(128);
    DECLARE @ruta_final   NVARCHAR(1000);
    DECLARE @sql          NVARCHAR(MAX);
    DECLARE @existe       INT;
    DECLARE @log_id       INT;
    DECLARE @inicio       DATETIME2(7);
    DECLARE @filas        BIGINT;
    DECLARE @suma         DECIMAL(18,2);
    DECLARE @msg          NVARCHAR(1000);
    DECLARE @errores      INT = 0;
    DECLARE @lote_inicio  DATETIME2(3) = SYSDATETIME();

    IF @lote_id IS NULL SET @lote_id = NEWID();

    IF @ruta_datos IS NULL OR LTRIM(RTRIM(@ruta_datos)) = N''
        SET @ruta_datos = @ruta_defecto;
    SET @ruta_datos = LTRIM(RTRIM(@ruta_datos));
    IF RIGHT(@ruta_datos, 1) <> N'\'
        SET @ruta_datos = @ruta_datos + N'\';

    /* Mapa de cargas: tabla, archivo y columna cuya suma sirve de control */
    DECLARE @cargas TABLE (
        orden INT, tabla NVARCHAR(200), archivo NVARCHAR(200), col_suma NVARCHAR(128)
    );
    INSERT INTO @cargas VALUES
        (1, N'bronze.fav_stores',          N'stores.csv',          NULL),
        (2, N'bronze.fav_oil',             N'oil.csv',             NULL),
        (3, N'bronze.fav_holidays_events', N'holidays_events.csv', NULL),
        (4, N'bronze.fav_transactions',    N'transactions.csv',    N'transactions'),
        (5, N'bronze.fav_train',           N'train.csv',           N'sales');

    PRINT '================================================';
    PRINT 'CARGANDO LA CAPA BRONCE';
    PRINT '>> Lote : ' + CAST(@lote_id AS NVARCHAR(50));
    PRINT '>> Ruta : ' + @ruta_datos;
    PRINT '================================================';

    WHILE @orden <= 5
    BEGIN
        SELECT @tabla = tabla, @archivo = archivo, @col_suma = col_suma
        FROM @cargas WHERE orden = @orden;

        SET @ruta_final = @ruta_datos + @archivo;
        SET @log_id = NULL;

        BEGIN TRY
            PRINT '>> [' + CAST(@orden AS NVARCHAR(2)) + '/5] ' + @tabla + '  <-  ' + @archivo;

            SET @inicio = SYSDATETIME();
            INSERT INTO etl.log_carga (lote_id, capa, procedimiento, tabla_destino, inicio, estado)
            VALUES (@lote_id, N'bronze', N'bronze.load_bronze', @tabla, @inicio, N'EN CURSO');
            SET @log_id = SCOPE_IDENTITY();

            /* 1) El archivo debe existir ANTES de vaciar la tabla */
            EXEC master.dbo.xp_fileexist @ruta_final, @existe OUTPUT;
            IF ISNULL(@existe, 0) <> 1
            BEGIN
                SET @msg = N'Archivo no encontrado: ' + @ruta_final;
                THROW 50001, @msg, 1;
            END;

            /* 2) Vaciado (carga completa, re-ejecutable) */
            SET @sql = N'TRUNCATE TABLE ' + @tabla + N';';
            EXEC sp_executesql @sql;

            /* 3) Carga masiva */
            /*ROWTERMINATOR 0x0a = salto de línea LF (formato de los CSV de Kaggle) mas abajo*/
            SET @sql = N'BULK INSERT ' + @tabla + N'
FROM ''' + REPLACE(@ruta_final, N'''', N'''''') + N'''
WITH (
    FORMAT          = ''CSV'',
    FIELDQUOTE      = ''"'',
    FIRSTROW        = 2,
    FIELDTERMINATOR = '','',
    ROWTERMINATOR   = ''0x0a'',
    TABLOCK,
    MAXERRORS       = 0,
    KEEPNULLS
);';
            EXEC sp_executesql @sql;

            /* 4) Cifras de control: filas y suma de la columna de control */
            SET @sql = N'SELECT @f = COUNT_BIG(*), @s = '
                     + CASE WHEN @col_suma IS NULL THEN N'NULL'
                            ELSE N'SUM(CAST(' + QUOTENAME(@col_suma) + N' AS DECIMAL(18,3)))' END
                     + N' FROM ' + @tabla + N';';
            EXEC sp_executesql @sql,
                 N'@f BIGINT OUTPUT, @s DECIMAL(18,2) OUTPUT',
                 @f = @filas OUTPUT, @s = @suma OUTPUT;

                             IF @filas = 0
                THROW 50003, N'La tabla quedo con 0 filas: revise archivo, permisos y terminadores.', 1;
            UPDATE etl.log_carga
            SET fin              = SYSDATETIME(),
                duracion_ms      = DATEDIFF(MILLISECOND, @inicio, SYSDATETIME()),
                filas_leidas     = @filas,
                filas_rechazadas = 0,
                filas_cargadas   = @filas,
                suma_destino     = @suma,
                estado           = N'OK'
            WHERE log_id = @log_id;

            PRINT '>>    Filas cargadas : ' + CAST(@filas AS NVARCHAR(20));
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

    SELECT log_id, tabla_destino, filas_cargadas, suma_destino, duracion_ms, estado, mensaje
    FROM etl.log_carga
    WHERE lote_id = @lote_id
    ORDER BY log_id;

    IF @errores > 0
        THROW 50002, N'La carga de Bronce termino con tablas en error. Revise etl.log_carga.', 1;
END;
GO