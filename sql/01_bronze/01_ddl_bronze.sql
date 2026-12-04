/*
===============================================================================
Script 01 - DDL de la capa Bronce (5 tablas crudas)
===============================================================================
Proposito:
    Crea una tabla bronze por cada CSV de origen (Corporacion Favorita):

      train.csv             -> bronze.fav_train
      stores.csv            -> bronze.fav_stores
      oil.csv               -> bronze.fav_oil
      holidays_events.csv   -> bronze.fav_holidays_events
      transactions.csv      -> bronze.fav_transactions

    Nomenclatura: <capa>.<sistema>_<archivo> (fav = Favorita).

Criterios de diseno:
    - Bronce NO modela: sin PK, FK, indices ni CHECK. Solo captura el dato.
    - Los nombres de columna son los del origen.
    - 'transferred' llega como texto (True/False); se convierte en Plata.
    - Los vacios del origen (ej. oil.dcoilwtico) quedan como NULL.

Parametros: ninguno. Re-ejecutable (DROP + CREATE de cada tabla).
===============================================================================
*/

USE DW_StoreSales;
GO

IF OBJECT_ID('bronze.fav_train', 'U') IS NOT NULL DROP TABLE bronze.fav_train;
GO
CREATE TABLE bronze.fav_train (
    id           INT,
    [date]       DATE,
    store_nbr    INT,
    family       NVARCHAR(50),
    sales        DECIMAL(18,3),
    onpromotion  INT
);
GO

IF OBJECT_ID('bronze.fav_stores', 'U') IS NOT NULL DROP TABLE bronze.fav_stores;
GO
CREATE TABLE bronze.fav_stores (
    store_nbr  INT,
    city       NVARCHAR(100),
    [state]    NVARCHAR(100),
    [type]     NVARCHAR(10),
    cluster    INT
);
GO

IF OBJECT_ID('bronze.fav_oil', 'U') IS NOT NULL DROP TABLE bronze.fav_oil;
GO
CREATE TABLE bronze.fav_oil (
    [date]      DATE,
    dcoilwtico  DECIMAL(10,3)       -- vacio = sin precio ese dia
);
GO

IF OBJECT_ID('bronze.fav_holidays_events', 'U') IS NOT NULL DROP TABLE bronze.fav_holidays_events;
GO
CREATE TABLE bronze.fav_holidays_events (
    [date]       DATE,
    [type]       NVARCHAR(50),
    locale       NVARCHAR(50),
    locale_name  NVARCHAR(100),
    [description] NVARCHAR(200),
    transferred  NVARCHAR(10)       -- 'True' / 'False' como texto
);
GO

IF OBJECT_ID('bronze.fav_transactions', 'U') IS NOT NULL DROP TABLE bronze.fav_transactions;
GO
CREATE TABLE bronze.fav_transactions (
    [date]        DATE,
    store_nbr     INT,
    transactions  INT
);
GO

SELECT s.name AS esquema, t.name AS tabla, COUNT(c.column_id) AS columnas
FROM sys.tables t
    INNER JOIN sys.schemas s ON s.schema_id = t.schema_id
    INNER JOIN sys.columns c ON c.object_id = t.object_id
WHERE s.name = 'bronze'
GROUP BY s.name, t.name
ORDER BY t.name;
GO