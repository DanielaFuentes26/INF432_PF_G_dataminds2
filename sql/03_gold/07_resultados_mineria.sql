/* INF432 - Rol B. Resultados reproducibles de mineria. No modifica hechos ni dimensiones. */
USE DW_StoreSales;
GO
SET XACT_ABORT ON;
BEGIN TRANSACTION;
IF OBJECT_ID('gold.resultado_pronosticos','U') IS NULL
CREATE TABLE gold.resultado_pronosticos (
 corrida VARCHAR(50) NOT NULL, modelo VARCHAR(40) NOT NULL, fase VARCHAR(10) NOT NULL,
 fecha_key INT NOT NULL, y_real DECIMAL(19,6) NULL, yhat DECIMAL(19,6) NOT NULL,
 yhat_lower DECIMAL(19,6) NULL, yhat_upper DECIMAL(19,6) NULL,
 CONSTRAINT PK_resultado_pronosticos PRIMARY KEY(corrida,modelo,fase,fecha_key),
 CONSTRAINT FK_resultado_pronosticos_fecha FOREIGN KEY(fecha_key) REFERENCES gold.dim_fecha(fecha_key),
 CHECK (fase IN ('prueba','futuro')), CHECK ((fase='prueba' AND y_real IS NOT NULL) OR (fase='futuro' AND y_real IS NULL)),
 CHECK ((yhat_lower IS NULL AND yhat_upper IS NULL) OR (yhat_lower IS NOT NULL AND yhat_upper IS NOT NULL AND yhat_lower<=yhat AND yhat<=yhat_upper))
);
IF OBJECT_ID('gold.resultado_metricas','U') IS NULL
CREATE TABLE gold.resultado_metricas (
 corrida VARCHAR(50) NOT NULL, modelo VARCHAR(40) NOT NULL, desde DATE NOT NULL, hasta DATE NOT NULL,
 n_prueba INT NOT NULL, mae DECIMAL(19,6) NOT NULL, rmse DECIMAL(19,6) NOT NULL, mape_pct DECIMAL(19,6) NOT NULL,
 seleccionado BIT NOT NULL,
 CONSTRAINT PK_resultado_metricas PRIMARY KEY(corrida,modelo), CHECK(n_prueba>0 AND desde<=hasta AND mae>=0 AND rmse>=0 AND mape_pct>=0)
);
IF OBJECT_ID('gold.resultado_segmentacion','U') IS NULL
CREATE TABLE gold.resultado_segmentacion (
 corrida VARCHAR(50) NOT NULL, tienda_key INT NOT NULL, segmento INT NOT NULL, k_elegido INT NOT NULL,
 desde DATE NOT NULL, hasta DATE NOT NULL, ventas_promedio_diario DECIMAL(19,6) NOT NULL,
 coef_variacion_ventas DECIMAL(19,9) NOT NULL, proporcion_ventas_filas_con_promocion DECIMAL(19,9) NOT NULL,
 ventas_por_transaccion DECIMAL(19,6) NOT NULL, silhouette_individual DECIMAL(19,9) NOT NULL,
 CONSTRAINT PK_resultado_segmentacion PRIMARY KEY(corrida,tienda_key),
 CONSTRAINT FK_resultado_segmentacion_tienda FOREIGN KEY(tienda_key) REFERENCES gold.dim_tienda(tienda_key),
 CHECK(k_elegido IN (3,5,7,9) AND segmento BETWEEN 1 AND k_elegido AND desde<=hasta),
 CHECK(proporcion_ventas_filas_con_promocion BETWEEN 0 AND 1 AND silhouette_individual BETWEEN -1 AND 1)
);
IF OBJECT_ID('gold.resultado_evaluacion_kmeans','U') IS NULL
CREATE TABLE gold.resultado_evaluacion_kmeans (
 corrida VARCHAR(50) NOT NULL, k INT NOT NULL, inercia DECIMAL(19,9) NOT NULL,
 silhouette DECIMAL(19,9) NOT NULL, davies_bouldin DECIMAL(19,9) NOT NULL,
 min_tiendas INT NOT NULL, max_tiendas INT NOT NULL, silhouette_media_cv DECIMAL(19,9) NULL, seleccionado BIT NOT NULL,
 CONSTRAINT PK_resultado_evaluacion_kmeans PRIMARY KEY(corrida,k), CHECK(k IN (3,5,7,9))
);
COMMIT TRANSACTION;
GO
SELECT name FROM sys.tables WHERE schema_id=SCHEMA_ID('gold') AND name IN ('resultado_pronosticos','resultado_metricas','resultado_segmentacion','resultado_evaluacion_kmeans') ORDER BY name;
GO
