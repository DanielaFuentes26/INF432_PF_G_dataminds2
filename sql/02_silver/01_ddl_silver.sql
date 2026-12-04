/*
===============================================================================
Script 01 - DDL de la capa Plata (5 tablas limpias)
===============================================================================
Proposito:
    Crea las tablas silver, una por cada tabla bronze (mismo nombre).

Criterios de diseno:
    - Tipos finales: transferred pasa de texto a BIT.
    - NOT NULL donde la regla de Plata garantiza el valor. Unica excepcion:
      oil.dcoilwtico, que conserva NULL (no se imputa en Plata).
    - dwh_create_date: fecha de ingreso al DW (la llena la base sola).
    - Sin PK/FK: las claves aparecen en la capa Oro.

Parametros: ninguno. Re-ejecutable (DROP + CREATE).
===============================================================================
*/

USE DW_StoreSales;
GO

IF OBJECT_ID('silver.fav_stores', 'U') IS NOT NULL DROP TABLE silver.fav_stores;
GO
CREATE TABLE silver.fav_stores (
    store_nbr        INT           NOT NULL,
    city             NVARCHAR(100) NOT NULL,
    [state]          NVARCHAR(100) NOT NULL,
    [type]           NVARCHAR(10)  NOT NULL,
    cluster          INT           NOT NULL,
    dwh_create_date  DATETIME2     NOT NULL CONSTRAINT DF_silver_fav_stores DEFAULT SYSDATETIME()
);
GO

IF OBJECT_ID('silver.fav_oil', 'U') IS NOT NULL DROP TABLE silver.fav_oil;
GO
CREATE TABLE silver.fav_oil (
    [date]           DATE          NOT NULL,
    dcoilwtico       DECIMAL(10,3) NULL,          -- NULL = sin cotizacion ese dia
    dwh_create_date  DATETIME2     NOT NULL CONSTRAINT DF_silver_fav_oil DEFAULT SYSDATETIME()
);
GO

IF OBJECT_ID('silver.fav_holidays_events', 'U') IS NOT NULL DROP TABLE silver.fav_holidays_events;
GO
CREATE TABLE silver.fav_holidays_events (
    [date]           DATE          NOT NULL,
    [type]           NVARCHAR(50)  NOT NULL,
    locale           NVARCHAR(50)  NOT NULL,
    locale_name      NVARCHAR(100) NOT NULL,
    [description]    NVARCHAR(200) NOT NULL,
    transferred      BIT           NOT NULL,      -- 1 = feriado movido a otra fecha
    dwh_create_date  DATETIME2     NOT NULL CONSTRAINT DF_silver_fav_holidays DEFAULT SYSDATETIME()
);
GO

IF OBJECT_ID('silver.fav_transactions', 'U') IS NOT NULL DROP TABLE silver.fav_transactions;
GO
CREATE TABLE silver.fav_transactions (
    [date]           DATE          NOT NULL,
    store_nbr        INT           NOT NULL,
    transactions     INT           NOT NULL,
    dwh_create_date  DATETIME2     NOT NULL CONSTRAINT DF_silver_fav_trx DEFAULT SYSDATETIME()
);
GO

IF OBJECT_ID('silver.fav_train', 'U') IS NOT NULL DROP TABLE silver.fav_train;
GO
CREATE TABLE silver.fav_train (
    id               INT           NOT NULL,
    [date]           DATE          NOT NULL,
    store_nbr        INT           NOT NULL,
    family           NVARCHAR(50)  NOT NULL,
    sales            DECIMAL(18,3) NOT NULL,
    onpromotion      INT           NOT NULL,
    dwh_create_date  DATETIME2     NOT NULL CONSTRAINT DF_silver_fav_train DEFAULT SYSDATETIME()
);
GO

SELECT s.name AS esquema, t.name AS tabla, COUNT(c.column_id) AS columnas
FROM sys.tables t
    INNER JOIN sys.schemas s ON s.schema_id = t.schema_id
    INNER JOIN sys.columns c ON c.object_id = t.object_id
WHERE s.name = 'silver'
GROUP BY s.name, t.name
ORDER BY t.name;
GO