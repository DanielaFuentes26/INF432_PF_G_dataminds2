/*
===============================================================================
ejecutar_todo.sql - Reconstruccion completa del DW (Bronce -> Plata -> Oro)
===============================================================================
Proposito:
    En una base vacia crea DW_StoreSales, todas las tablas, procedimientos y
    vistas, y ejecuta DOS cargas completas seguidas (Bronce -> Plata -> Oro)
    para comprobar que no se duplican datos. Al final compara las cifras.

Uso (PowerShell, DESDE LA CARPETA sql; modo SQLCMD):
    $env:RutaDatos = "<repositorio>\data\raw"
    cd <repositorio>\sql
    sqlcmd -S . -E -C -b -f 65001 -i ejecutar_todo.sql

    -S .   servidor (en una instancia con nombre: -S ".\NOMBREINSTANCIA")
    RutaDatos: carpeta con los CSV de Kaggle (ruta del SERVIDOR SQL, sin "\" final)

ADVERTENCIA:
    00_init.sql ELIMINA la base DW_StoreSales si existe. No ejecutar si hay
    una base con trabajo que se quiera conservar.

No incluye: los resultados de mineria (se cargan con Python, ver README).
===============================================================================
*/
:on error exit

PRINT '=== 1. Base de datos, esquemas y control ===';
:r .\00_base_y_esquemas\00_init.sql

PRINT '=== 2. Bronce: tablas y procedimiento ===';
:r .\01_bronze\01_ddl_bronze.sql
:r .\01_bronze\02_sp_load_bronze.sql

PRINT '=== 3. Plata: tablas y procedimiento ===';
:r .\02_silver\01_ddl_silver.sql
:r .\02_silver\02_sp_load_silver.sql

PRINT '=== 4. Oro: dimensiones, hechos, orquestador, vistas y resultados ===';
:r .\03_gold\01_ddl_dimensiones.sql
:r .\03_gold\02_sp_load_dimensiones.sql
:r .\03_gold\03_ddl_hechos.sql
:r .\03_gold\04_sp_load_hechos.sql
:r .\03_gold\09_sp_load_gold.sql
:r .\03_gold\06_vistas_mineria.sql
:r .\03_gold\07_resultados_mineria.sql

USE DW_StoreSales;
GO

PRINT '=== 5. Carga completa 1 de 2 ===';
DECLARE @lote UNIQUEIDENTIFIER = NEWID();
EXEC bronze.load_bronze @ruta_datos = N'$(RutaDatos)', @lote_id = @lote;
EXEC silver.load_silver @lote_id = @lote;
EXEC gold.load_gold     @lote_id = @lote;
GO

PRINT '=== 6. Carga completa 2 de 2 (comprobacion de re-ejecucion) ===';
DECLARE @lote UNIQUEIDENTIFIER = NEWID();
EXEC bronze.load_bronze @ruta_datos = N'$(RutaDatos)', @lote_id = @lote;
EXEC silver.load_silver @lote_id = @lote;
EXEC gold.load_gold     @lote_id = @lote;
GO

PRINT '=== 7. Cifras de control: carga 1 vs carga 2 (esperado: todo OK) ===';
;WITH corridas AS (
    SELECT lote_id, ROW_NUMBER() OVER (ORDER BY MIN(inicio)) AS corrida
    FROM etl.log_carga
    GROUP BY lote_id
)
SELECT g.capa, g.tabla_destino,
       MAX(CASE WHEN c.corrida = 1 THEN g.filas_cargadas END) AS filas_carga_1,
       MAX(CASE WHEN c.corrida = 2 THEN g.filas_cargadas END) AS filas_carga_2,
       MAX(CASE WHEN c.corrida = 1 THEN g.suma_destino END)   AS suma_carga_1,
       MAX(CASE WHEN c.corrida = 2 THEN g.suma_destino END)   AS suma_carga_2,
       CASE WHEN MAX(CASE WHEN c.corrida = 1 THEN g.filas_cargadas END)
                 = MAX(CASE WHEN c.corrida = 2 THEN g.filas_cargadas END)
             AND ISNULL(MAX(CASE WHEN c.corrida = 1 THEN g.suma_destino END), 0)
                 = ISNULL(MAX(CASE WHEN c.corrida = 2 THEN g.suma_destino END), 0)
            THEN N'OK' ELSE N'REVISAR' END AS resultado
FROM etl.log_carga g
JOIN corridas c ON c.lote_id = g.lote_id
GROUP BY g.capa, g.tabla_destino
ORDER BY CASE g.capa WHEN N'bronze' THEN 1 WHEN N'silver' THEN 2 ELSE 3 END,
         g.tabla_destino;
GO