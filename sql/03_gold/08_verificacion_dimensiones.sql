/* INF432 - Rol B | Verificacion de estabilidad de claves y recarga.
   Requiere el procedimiento gold.load_dimensiones instalado.
   La recarga escribe sus entradas normales en etl.log_carga. */
USE DW_StoreSales;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;

SELECT fecha_key, fecha INTO #antes_fecha FROM gold.dim_fecha;
SELECT tienda_key, store_nbr INTO #antes_tienda FROM gold.dim_tienda;
SELECT familia_key, family INTO #antes_familia FROM gold.dim_familia;
SELECT promocion_key, tiene_promocion INTO #antes_promocion FROM gold.dim_promocion;
SELECT evento_key, [type], locale, locale_name, [description], transferred INTO #antes_evento FROM gold.dim_evento;

EXEC gold.load_dimensiones;

IF EXISTS (SELECT fecha_key, fecha FROM #antes_fecha EXCEPT SELECT fecha_key, fecha FROM gold.dim_fecha)
   OR EXISTS (SELECT fecha_key, fecha FROM gold.dim_fecha EXCEPT SELECT fecha_key, fecha FROM #antes_fecha)
    THROW 50010, 'Cambio en claves o miembros de dim_fecha.', 1;
IF EXISTS (SELECT tienda_key, store_nbr FROM #antes_tienda EXCEPT SELECT tienda_key, store_nbr FROM gold.dim_tienda)
   OR EXISTS (SELECT tienda_key, store_nbr FROM gold.dim_tienda EXCEPT SELECT tienda_key, store_nbr FROM #antes_tienda)
    THROW 50010, 'Cambio en claves o miembros de dim_tienda.', 1;
IF EXISTS (SELECT familia_key, family FROM #antes_familia EXCEPT SELECT familia_key, family FROM gold.dim_familia)
   OR EXISTS (SELECT familia_key, family FROM gold.dim_familia EXCEPT SELECT familia_key, family FROM #antes_familia)
    THROW 50010, 'Cambio en claves o miembros de dim_familia.', 1;
IF EXISTS (SELECT promocion_key, tiene_promocion FROM #antes_promocion EXCEPT SELECT promocion_key, tiene_promocion FROM gold.dim_promocion)
   OR EXISTS (SELECT promocion_key, tiene_promocion FROM gold.dim_promocion EXCEPT SELECT promocion_key, tiene_promocion FROM #antes_promocion)
    THROW 50010, 'Cambio en claves o miembros de dim_promocion.', 1;
IF EXISTS (SELECT evento_key, [type], locale, locale_name, [description], transferred FROM #antes_evento EXCEPT SELECT evento_key, [type], locale, locale_name, [description], transferred FROM gold.dim_evento)
   OR EXISTS (SELECT evento_key, [type], locale, locale_name, [description], transferred FROM gold.dim_evento EXCEPT SELECT evento_key, [type], locale, locale_name, [description], transferred FROM #antes_evento)
    THROW 50010, 'Cambio en claves o miembros de dim_evento.', 1;

SELECT 'dim_fecha' AS dimension, COUNT(*) AS registros, 'OK' AS claves_estables FROM gold.dim_fecha
UNION ALL SELECT 'dim_tienda', COUNT(*), 'OK' FROM gold.dim_tienda
UNION ALL SELECT 'dim_familia', COUNT(*), 'OK' FROM gold.dim_familia
UNION ALL SELECT 'dim_promocion', COUNT(*), 'OK' FROM gold.dim_promocion
UNION ALL SELECT 'dim_evento', COUNT(*), 'OK' FROM gold.dim_evento;

-- Valida que el precio de cada fecha sea el ultimo disponible hasta ese dia.
IF EXISTS (
    SELECT 1 FROM gold.dim_fecha d
    OUTER APPLY (SELECT TOP (1) o.dcoilwtico FROM silver.fav_oil o
                 WHERE o.[date] <= d.fecha AND o.dcoilwtico IS NOT NULL
                 ORDER BY o.[date] DESC) p
    WHERE d.fecha_key <> -1 AND (
         d.precio_petroleo <> CONVERT(DECIMAL(10,3),p.dcoilwtico)
         OR (d.precio_petroleo IS NULL AND p.dcoilwtico IS NOT NULL)
         OR (d.precio_petroleo IS NOT NULL AND p.dcoilwtico IS NULL))
)
    THROW 50011, 'Imputacion de petroleo no coincide con ultimo valor conocido.', 1;
SELECT 'OK' AS control_petroleo, MIN([date]) AS primera_cotizacion
FROM silver.fav_oil WHERE dcoilwtico IS NOT NULL;
GO
