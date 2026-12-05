/*
===============================================================================
Script 01 - DDL de dimensiones de la capa Oro
===============================================================================
Proyecto: INF432 - DataMinds2
Base de datos: DW_StoreSales
Responsable: Rol B - Modelado y mineria de datos

Proposito:
    Crear las dimensiones del modelo dimensional.
    Definir claves sustitutas y restricciones de integridad.

Origen:
    Capa Silver.

Decisiones apoyadas:
    D1: Planificacion de abastecimiento.
    D2: Segmentacion de tiendas.
    D3: Estrategias promocionales.
===============================================================================
*/
USE DW_StoreSales;


GO
-- 1. DIMENSION FECHA
IF OBJECT_ID('gold.dim_fecha', 'U') IS NULL
    BEGIN
        CREATE TABLE gold.dim_fecha (
            fecha_key           INT             PRIMARY KEY,
            fecha               DATE            NULL UNIQUE,
            anio                SMALLINT        NULL,
            semestre            TINYINT         NULL,
            trimestre           TINYINT         NULL,
            mes                 TINYINT         NULL,
            nombre_mes          NVARCHAR (20)   NULL,
            semana_iso          TINYINT         NULL,
            inicio_semana       DATE            NULL,
            dia                 TINYINT         NULL,
            dia_semana          TINYINT         NULL,
            nombre_dia          NVARCHAR (20)   NULL,
            es_fin_semana       BIT             NULL,
            tiene_datos_ventas  BIT             NULL,
            es_feriado_nacional BIT             NULL,
            dwh_create_date     DATETIME2       DEFAULT SYSDATETIME() NOT NULL
        );
    END


GO
-- Migracion no destructiva para bases Oro creadas con el diseno anterior.
IF COL_LENGTH(N'gold.dim_fecha', N'precio_petroleo') IS NOT NULL
BEGIN
    ALTER TABLE gold.dim_fecha DROP COLUMN precio_petroleo;
END;
GO

-- 2. DIMENSION TIENDA
IF OBJECT_ID('gold.dim_tienda', 'U') IS NULL
    BEGIN
        CREATE TABLE gold.dim_tienda (
            tienda_key          INT            IDENTITY (1, 1) PRIMARY KEY,
            store_nbr           INT            NOT NULL UNIQUE,
            city                NVARCHAR (100) NOT NULL,
            state               NVARCHAR (100) NOT NULL,
            type                NVARCHAR (10)  NOT NULL,
            cluster             INT            NOT NULL,
            fecha_primera_venta DATE           NULL,
            dwh_create_date     DATETIME2      DEFAULT SYSDATETIME() NOT NULL
        );
    END


GO
-- 3. DIMENSION FAMILIA
IF OBJECT_ID('gold.dim_familia', 'U') IS NULL
    BEGIN
        CREATE TABLE gold.dim_familia (
            familia_key     INT           IDENTITY (1, 1) PRIMARY KEY,
            family          NVARCHAR (50) NOT NULL UNIQUE,
            dwh_create_date DATETIME2     DEFAULT SYSDATETIME() NOT NULL
        );
    END


GO
-- 4. DIMENSION PROMOCION
IF OBJECT_ID('gold.dim_promocion', 'U') IS NULL
    BEGIN
        CREATE TABLE gold.dim_promocion (
            promocion_key   INT           PRIMARY KEY,
            tiene_promocion BIT           NULL UNIQUE,
            descripcion     NVARCHAR (50) NOT NULL,
            dwh_create_date DATETIME2     DEFAULT SYSDATETIME() NOT NULL
        );
    END


GO
-- 5. DIMENSION EVENTO
IF OBJECT_ID('gold.dim_evento', 'U') IS NULL
    BEGIN
        CREATE TABLE gold.dim_evento (
            evento_key      INT            IDENTITY (1, 1) PRIMARY KEY,
            type            NVARCHAR (50)  NOT NULL,
            locale          NVARCHAR (50)  NOT NULL,
            locale_name     NVARCHAR (100) NOT NULL,
            description     NVARCHAR (200) NOT NULL,
            transferred     BIT            NOT NULL,
            dwh_create_date DATETIME2      DEFAULT SYSDATETIME() NOT NULL,
            CONSTRAINT UQ_dim_evento UNIQUE (type, locale, locale_name, description, transferred)
        );
    END


GO
-- 6. VERIFICACION DE LAS DIMENSIONES
SELECT   s.name AS esquema,
         t.name AS tabla,
         COUNT(c.column_id) AS columnas
FROM     sys.tables AS t
         INNER JOIN
         sys.schemas AS s
         ON t.schema_id = s.schema_id
         INNER JOIN
         sys.columns AS c
         ON t.object_id = c.object_id
WHERE    s.name = 'gold'
GROUP BY s.name, t.name
ORDER BY t.name;
