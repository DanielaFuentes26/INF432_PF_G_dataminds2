/*
===============================================================================
Script 05 - Verificacion de los hechos de la capa Oro
Ejecutar DESPUES de:  EXEC gold.load_hechos;
===============================================================================
*/
USE DW_StoreSales;
GO

/* 1) Bitacora de la ultima corrida de hechos */
SELECT tabla_destino, filas_leidas, filas_cargadas, suma_origen, suma_destino,
       duracion_ms, estado, mensaje
FROM etl.log_carga
WHERE procedimiento = N'gold.load_hechos'
  AND lote_id = (SELECT TOP 1 lote_id FROM etl.log_carga
                 WHERE procedimiento = N'gold.load_hechos' ORDER BY log_id DESC)
ORDER BY log_id;
GO

/* 2) Conciliacion Plata vs Oro (diferencia esperada: 0) */
SELECT N'ventas' AS hecho,
       (SELECT COUNT_BIG(*) FROM silver.fav_train)          AS filas_plata,
       (SELECT COUNT_BIG(*) FROM gold.fact_ventas)          AS filas_oro,
       (SELECT SUM(sales) FROM silver.fav_train)            AS suma_plata,
       (SELECT SUM(sales) FROM gold.fact_ventas)            AS suma_oro,
       (SELECT SUM(sales) FROM silver.fav_train) - (SELECT SUM(sales) FROM gold.fact_ventas) AS diferencia
UNION ALL
SELECT N'transacciones',
       (SELECT COUNT_BIG(*) FROM silver.fav_transactions),
       (SELECT COUNT_BIG(*) FROM gold.fact_transacciones),
       (SELECT SUM(CAST(transactions AS DECIMAL(18,3))) FROM silver.fav_transactions),
       (SELECT SUM(CAST(transacciones AS DECIMAL(18,3))) FROM gold.fact_transacciones),
       (SELECT SUM(CAST(transactions AS DECIMAL(18,3))) FROM silver.fav_transactions)
     - (SELECT SUM(CAST(transacciones AS DECIMAL(18,3))) FROM gold.fact_transacciones)
UNION ALL
SELECT N'eventos',
       (SELECT COUNT_BIG(*) FROM silver.fav_holidays_events),
       (SELECT COUNT_BIG(*) FROM gold.fact_eventos),
       NULL, NULL, NULL;
GO

/* 3) Claves desconocidas (-1). Esperado: 0 en todas */
SELECT N'fact_ventas' AS hecho, COUNT(*) AS filas_con_clave_desconocida
FROM gold.fact_ventas WHERE fecha_key = -1 OR tienda_key = -1 OR familia_key = -1
UNION ALL
SELECT N'fact_transacciones', COUNT(*)
FROM gold.fact_transacciones WHERE fecha_key = -1 OR tienda_key = -1
UNION ALL
SELECT N'fact_eventos', COUNT(*)
FROM gold.fact_eventos WHERE fecha_key = -1 OR evento_key = -1;
GO

/* 4) Petroleo: 1.704 dias, 1.175 cotizados, sin precio solo al inicio */
SELECT COUNT(*) AS dias,
       MIN(d.fecha) AS desde, MAX(d.fecha) AS hasta,
       SUM(CAST(p.es_cotizado AS INT)) AS dias_cotizados,
       SUM(CASE WHEN p.precio_ultimo_conocido IS NULL THEN 1 ELSE 0 END) AS dias_sin_ningun_precio
FROM gold.fact_petroleo p
JOIN gold.dim_fecha d ON d.fecha_key = p.fecha_key;
GO

/* 5) Prueba del modelo estrella: las uniones funcionan */
SELECT TOP 5 f.family, SUM(v.sales) AS ventas
FROM gold.fact_ventas v
JOIN gold.dim_familia f ON f.familia_key = v.familia_key
GROUP BY f.family
ORDER BY ventas DESC;

SELECT d.anio, pr.descripcion AS promocion, SUM(v.sales) AS ventas
FROM gold.fact_ventas v
JOIN gold.dim_fecha d      ON d.fecha_key = v.fecha_key
JOIN gold.dim_promocion pr ON pr.promocion_key = v.promocion_key
GROUP BY d.anio, pr.descripcion
ORDER BY d.anio, pr.descripcion;
GO