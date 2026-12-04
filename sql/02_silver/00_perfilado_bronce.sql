/*
===============================================================================
Perfilado de Bronce (insumo para disenar Plata y para la bitacora ETL)
Solo consulta: no modifica ningun dato.
===============================================================================
*/
USE DW_StoreSales;
GO

/* ---------- TRAIN ---------- */

-- T1. Calidad general
SELECT COUNT_BIG(*) AS filas,
       SUM(CASE WHEN id IS NULL          THEN 1 ELSE 0 END) AS id_nulos,
       SUM(CASE WHEN [date] IS NULL      THEN 1 ELSE 0 END) AS fecha_nulos,
       SUM(CASE WHEN store_nbr IS NULL   THEN 1 ELSE 0 END) AS tienda_nulos,
       SUM(CASE WHEN family IS NULL      THEN 1 ELSE 0 END) AS familia_nulos,
       SUM(CASE WHEN sales IS NULL       THEN 1 ELSE 0 END) AS ventas_nulos,
       SUM(CASE WHEN onpromotion IS NULL THEN 1 ELSE 0 END) AS promo_nulos,
       SUM(CASE WHEN sales < 0           THEN 1 ELSE 0 END) AS ventas_negativas,
       SUM(CASE WHEN sales <> FLOOR(sales) THEN 1 ELSE 0 END) AS ventas_con_decimales,
       SUM(CASE WHEN onpromotion < 0     THEN 1 ELSE 0 END) AS promo_negativas,
       SUM(CASE WHEN family <> TRIM(family) THEN 1 ELSE 0 END) AS familia_con_espacios
FROM bronze.fav_train;

-- T2. Duplicados: por id y por llave natural (fecha, tienda, familia)
SELECT (SELECT COUNT(*) FROM (SELECT id FROM bronze.fav_train
                              GROUP BY id HAVING COUNT(*) > 1) a)          AS id_duplicados,
       (SELECT COUNT(*) FROM (SELECT [date], store_nbr, family FROM bronze.fav_train
                              GROUP BY [date], store_nbr, family
                              HAVING COUNT(*) > 1) b)                      AS llave_duplicada;

-- T3. Cuadricula: toda tienda-dia debe tener 33 familias
SELECT COUNT(*) AS tienda_dia_incompleta
FROM (SELECT [date], store_nbr FROM bronze.fav_train
      GROUP BY [date], store_nbr HAVING COUNT(*) <> 33) t;

-- T4. Fechas del rango que no existen en train
WITH calendario AS (
    SELECT CAST('2013-01-01' AS DATE) AS d
    UNION ALL
    SELECT DATEADD(DAY, 1, d) FROM calendario WHERE d < '2017-08-15'
),
fechas_train AS (SELECT DISTINCT [date] AS d FROM bronze.fav_train)
SELECT c.d AS fecha_faltante
FROM calendario c LEFT JOIN fechas_train f ON f.d = c.d
WHERE f.d IS NULL
ORDER BY c.d
OPTION (MAXRECURSION 0);

-- T5. Tienda-dia con ventas totales en 0 (posible cierre)
SELECT COUNT(*) AS tienda_dia_sin_ventas
FROM (SELECT [date], store_nbr FROM bronze.fav_train
      GROUP BY [date], store_nbr HAVING SUM(sales) = 0) t;

-- T6. Tiendas cuya primera venta es posterior a enero de 2013 (aperturas tardias)
SELECT store_nbr,
       MIN(CASE WHEN sales > 0 THEN [date] END) AS primera_venta
FROM bronze.fav_train
GROUP BY store_nbr
HAVING MIN(CASE WHEN sales > 0 THEN [date] END) > '2013-01-31'
ORDER BY primera_venta;

/* ---------- STORES ---------- */

-- S1. Duplicados, nulos y espacios
SELECT COUNT(*) AS filas,
       COUNT(DISTINCT store_nbr) AS tiendas_distintas,
       SUM(CASE WHEN city <> TRIM(city) OR [state] <> TRIM([state])
                  OR [type] <> TRIM([type]) THEN 1 ELSE 0 END) AS con_espacios,
       SUM(CASE WHEN city IS NULL OR [state] IS NULL OR [type] IS NULL
                  OR cluster IS NULL THEN 1 ELSE 0 END)        AS con_nulos,
       COUNT(DISTINCT city) AS ciudades, COUNT(DISTINCT [state]) AS estados,
       COUNT(DISTINCT cluster) AS clusters
FROM bronze.fav_stores;

-- S2. Dominio de type
SELECT [type], COUNT(*) AS tiendas FROM bronze.fav_stores GROUP BY [type] ORDER BY [type];

/* ---------- INTEGRIDAD ENTRE TABLAS ---------- */

-- R1. Tiendas de train y transactions que no existen en stores
SELECT N'train' AS origen, COUNT(DISTINCT t.store_nbr) AS tiendas_huerfanas
FROM bronze.fav_train t
WHERE NOT EXISTS (SELECT 1 FROM bronze.fav_stores s WHERE s.store_nbr = t.store_nbr)
UNION ALL
SELECT N'transactions', COUNT(DISTINCT t.store_nbr)
FROM bronze.fav_transactions t
WHERE NOT EXISTS (SELECT 1 FROM bronze.fav_stores s WHERE s.store_nbr = t.store_nbr);

/* ---------- OIL ---------- */

-- O1. Rango, duplicados, nulos y valores no positivos
SELECT COUNT(*) AS filas, COUNT(DISTINCT [date]) AS fechas_distintas,
       MIN([date]) AS fecha_min, MAX([date]) AS fecha_max,
       SUM(CASE WHEN dcoilwtico IS NULL THEN 1 ELSE 0 END) AS nulos,
       SUM(CASE WHEN dcoilwtico <= 0    THEN 1 ELSE 0 END) AS no_positivos,
       MIN(dcoilwtico) AS precio_min, MAX(dcoilwtico) AS precio_max
FROM bronze.fav_oil;

-- O2. Fechas de train sin fila en oil (dias sin cotizacion)
SELECT COUNT(*) AS fechas_train_sin_oil
FROM (SELECT DISTINCT [date] FROM bronze.fav_train) d
WHERE NOT EXISTS (SELECT 1 FROM bronze.fav_oil o WHERE o.[date] = d.[date]);

/* ---------- HOLIDAYS_EVENTS ---------- */

-- H1. Tipos, ambito y transferencia
SELECT [type], locale, transferred, COUNT(*) AS filas
FROM bronze.fav_holidays_events
GROUP BY [type], locale, transferred
ORDER BY [type], locale, transferred;

-- H2. Fechas con varios eventos, duplicados exactos y espacios
SELECT (SELECT COUNT(*) FROM (SELECT [date] FROM bronze.fav_holidays_events
                              GROUP BY [date] HAVING COUNT(*) > 1) a)  AS fechas_con_varios_eventos,
       (SELECT COUNT(*) FROM (SELECT [date], [type], locale, locale_name
                              FROM bronze.fav_holidays_events
                              GROUP BY [date], [type], locale, locale_name
                              HAVING COUNT(*) > 1) b)                   AS duplicados_llave,
       (SELECT COUNT(*) FROM bronze.fav_holidays_events
        WHERE [type] <> TRIM([type]) OR locale <> TRIM(locale)
           OR locale_name <> TRIM(locale_name)
           OR [description] <> TRIM([description]))                     AS con_espacios;

/* ---------- TRANSACTIONS ---------- */

-- X1. Rango, nulos, no positivos y duplicados (fecha, tienda)
SELECT COUNT(*) AS filas, MIN([date]) AS fecha_min, MAX([date]) AS fecha_max,
       SUM(CASE WHEN [date] IS NULL OR store_nbr IS NULL
                  OR transactions IS NULL THEN 1 ELSE 0 END) AS con_nulos,
       SUM(CASE WHEN transactions <= 0 THEN 1 ELSE 0 END)     AS no_positivas,
       (SELECT COUNT(*) FROM (SELECT [date], store_nbr FROM bronze.fav_transactions
                              GROUP BY [date], store_nbr HAVING COUNT(*) > 1) d) AS llave_duplicada
FROM bronze.fav_transactions;
GO