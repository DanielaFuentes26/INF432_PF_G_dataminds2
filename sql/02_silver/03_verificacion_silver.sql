/*
===============================================================================
Script 03 - Verificacion de la capa Plata
Ejecutar DESPUES de:  EXEC silver.load_silver;
===============================================================================
*/
USE DW_StoreSales;
GO

/* 1) Conciliacion de la ultima corrida de Plata */
SELECT tabla_destino, filas_leidas, filas_rechazadas, filas_cargadas,
       CASE WHEN filas_leidas = filas_cargadas + filas_rechazadas THEN N'OK' ELSE N'REVISAR' END AS cuadra,
       suma_origen, suma_destino, estado
FROM etl.log_carga
WHERE capa = N'silver'
  AND lote_id = (SELECT TOP 1 lote_id FROM etl.log_carga WHERE capa = N'silver' ORDER BY log_id DESC)
ORDER BY log_id;
GO

/* 2) Filas rechazadas de la ultima corrida, por tabla y regla */
SELECT tabla_origen, regla, COUNT(*) AS filas
FROM etl.rechazos
WHERE capa = N'silver'
  AND lote_id = (SELECT TOP 1 lote_id FROM etl.log_carga WHERE capa = N'silver' ORDER BY log_id DESC)
GROUP BY tabla_origen, regla;

SELECT clave_registro, regla, detalle
FROM etl.rechazos
WHERE capa = N'silver'
  AND lote_id = (SELECT TOP 1 lote_id FROM etl.log_carga WHERE capa = N'silver' ORDER BY log_id DESC);
GO

/* 3) Llaves unicas (esperado: 0 en las 4 primeras) */
SELECT N'stores: store_nbr duplicado' AS control, COUNT(*) AS filas
FROM (SELECT store_nbr FROM silver.fav_stores GROUP BY store_nbr HAVING COUNT(*) > 1) a
UNION ALL
SELECT N'oil: fecha duplicada', COUNT(*)
FROM (SELECT [date] FROM silver.fav_oil GROUP BY [date] HAVING COUNT(*) > 1) b
UNION ALL
SELECT N'transactions: fecha-tienda duplicada', COUNT(*)
FROM (SELECT [date], store_nbr FROM silver.fav_transactions GROUP BY [date], store_nbr HAVING COUNT(*) > 1) c
UNION ALL
SELECT N'train: fecha-tienda-familia duplicada', COUNT(*)
FROM (SELECT [date], store_nbr, family FROM silver.fav_train GROUP BY [date], store_nbr, family HAVING COUNT(*) > 1) d;
GO

/* 4) Cuadricula de train: 54 tiendas x 33 familias x 1.684 dias = 3.000.888 */
SELECT COUNT(DISTINCT store_nbr) AS tiendas, COUNT(DISTINCT family) AS familias,
       COUNT(DISTINCT [date]) AS dias, COUNT(*) AS filas,
       COUNT(DISTINCT store_nbr) * COUNT(DISTINCT family) * COUNT(DISTINCT [date]) AS esperado
FROM silver.fav_train;
GO

/* 5) Dominios y nulos documentados */
SELECT transferred, COUNT(*) AS filas FROM silver.fav_holidays_events GROUP BY transferred;

SELECT SUM(CASE WHEN dcoilwtico IS NULL THEN 1 ELSE 0 END) AS oil_nulos_conservados,
       COUNT(*) AS oil_filas
FROM silver.fav_oil;
GO

/* 6) Fechas con varios eventos y la llave duplicada de feriados (para documentarla) */
SELECT [date], [type], locale, locale_name, COUNT(*) AS veces
FROM silver.fav_holidays_events
GROUP BY [date], [type], locale, locale_name
HAVING COUNT(*) > 1;

SELECT h.*
FROM silver.fav_holidays_events h
WHERE EXISTS (SELECT 1 FROM silver.fav_holidays_events x
              WHERE x.[date] = h.[date] AND x.[type] = h.[type]
                AND x.locale = h.locale AND x.locale_name = h.locale_name
              GROUP BY x.[date], x.[type], x.locale, x.locale_name HAVING COUNT(*) > 1);
GO

/* 7) Auditoria: dwh_create_date */
SELECT N'fav_train' AS tabla, MIN(dwh_create_date) AS primera, MAX(dwh_create_date) AS ultima, COUNT(*) AS filas
FROM silver.fav_train;
GO