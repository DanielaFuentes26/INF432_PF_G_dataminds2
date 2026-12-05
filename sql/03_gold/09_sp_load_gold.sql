/*
===============================================================================
Script 09 - Orquestador de la capa Oro: gold.load_gold
Carga primero las dimensiones y despues los hechos, con el mismo lote_id.
Ejemplo: EXEC gold.load_gold;
===============================================================================
*/
USE DW_StoreSales;
GO

CREATE OR ALTER PROCEDURE gold.load_gold
    @lote_id UNIQUEIDENTIFIER = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @lote_id IS NULL SET @lote_id = NEWID();

    EXEC gold.load_dimensiones @lote_id = @lote_id;
    EXEC gold.load_hechos      @lote_id = @lote_id;
END;
GO