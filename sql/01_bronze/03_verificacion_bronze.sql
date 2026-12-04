/*
===============================================================================
Script 03 - Verificacion de la capa Bronce
===============================================================================
Ejecutar DESPUES de:  EXEC bronze.load_bronze;
===============================================================================
*/

USE DW_StoreSales;
GO

/* 1) Completitud: filas reales vs. filas del CSV (lineas - 1) */
WITH esperado (tabla, filas_csv) AS (
    SELECT N'fav_train',           3000888 UNION ALL
    SELECT N'fav_stores',               54 UNION ALL
    SELECT N'fav_oil',                1218 UNION ALL
    SELECT N'fav_holidays_events',     350 UNION ALL
    SELECT N'fav_transactions',      83488
),
reales AS (
    SELECT t.name AS tabla, SUM(p.rows) AS filas
    FROM sys.tables t
        INNER JOIN sys.schemas s    ON s.schema_id = t.schema_id
        INNER JOIN sys.partitions p ON p.object_id = t.object_id
    WHERE s.name = 'bronze' AND p.index_id IN (0, 1)
    GROUP BY t.name
)
SELECT e.tabla, e.filas_csv, ISNULL(r.filas, 0) AS filas_bronze,
       CASE WHEN ISNULL(r.filas, 0) = e.filas_csv THEN N'OK' ELSE N'REVISAR' END AS resultado
FROM esperado e LEFT JOIN reales r ON r.tabla = e.tabla
ORDER BY e.tabla;
GO

/* 2) Esquema: cada dato en su columna */
SELECT TOP 5 * FROM bronze.fav_train;
SELECT TOP 5 * FROM bronze.fav_stores;
SELECT TOP 5 * FROM bronze.fav_oil;
SELECT TOP 5 * FROM bronze.fav_holidays_events;
SELECT TOP 5 * FROM bronze.fav_transactions;
GO

/* 3) Rangos y dominios (se documentan, no se corrigen en Bronce) */
SELECT MIN([date]) AS fecha_min, MAX([date]) AS fecha_max,
       COUNT(DISTINCT [date]) AS dias_distintos,
       COUNT(DISTINCT store_nbr) AS tiendas,
       COUNT(DISTINCT family) AS familias
FROM bronze.fav_train;

SELECT SUM(CASE WHEN dcoilwtico IS NULL THEN 1 ELSE 0 END) AS oil_nulos,
       COUNT(*) AS oil_total
FROM bronze.fav_oil;

SELECT transferred, COUNT(*) AS filas
FROM bronze.fav_holidays_events GROUP BY transferred;
GO

/* 4) Bitacora: dos corridas seguidas deben dar las mismas cifras */
SELECT lote_id, tabla_destino, filas_cargadas, suma_destino, duracion_ms, estado
FROM etl.log_carga
WHERE capa = N'bronze'
ORDER BY log_id;
GO