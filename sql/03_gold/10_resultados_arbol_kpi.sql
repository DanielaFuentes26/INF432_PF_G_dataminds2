/* INF432 - DataMinds2 | Rol C | Resultados del arbol de decision (D3) y del KPI de promocion.
   Tablas de resultados en Oro. No modifican hechos ni dimensiones.
   Se pueden crear varias veces sin error.
*/
USE DW_StoreSales;
GO
SET NOCOUNT ON;

IF OBJECT_ID(N'gold.resultado_arbol_promocion_metricas', N'U') IS NULL
CREATE TABLE gold.resultado_arbol_promocion_metricas (
    corrida NVARCHAR(60) NOT NULL,
    metrica NVARCHAR(80) NOT NULL,
    valor FLOAT NOT NULL,
    CONSTRAINT PK_resultado_arbol_promocion_metricas PRIMARY KEY (corrida, metrica)
);
GO

IF OBJECT_ID(N'gold.resultado_arbol_promocion_predicciones', N'U') IS NULL
CREATE TABLE gold.resultado_arbol_promocion_predicciones (
    corrida NVARCHAR(60) NOT NULL,
    anio SMALLINT NOT NULL,
    mes TINYINT NOT NULL,
    familia NVARCHAR(60) NOT NULL,
    particion NVARCHAR(20) NOT NULL,
    promocion_alta_real TINYINT NOT NULL,
    promocion_alta_predicha TINYINT NOT NULL,
    CONSTRAINT PK_resultado_arbol_promocion_predicciones PRIMARY KEY (corrida, anio, mes, familia)
);
GO

IF OBJECT_ID(N'gold.resultado_kpi_promocion', N'U') IS NULL
CREATE TABLE gold.resultado_kpi_promocion (
    corrida NVARCHAR(60) NOT NULL,
    familia NVARCHAR(60) NOT NULL,
    meses_validos INT NOT NULL,
    incremento_mediano_pct FLOAT NULL,
    incremento_minimo_pct FLOAT NULL,
    incremento_maximo_pct FLOAT NULL,
    suficiente_para_interpretar BIT NOT NULL,
    CONSTRAINT PK_resultado_kpi_promocion PRIMARY KEY (corrida, familia)
);
GO