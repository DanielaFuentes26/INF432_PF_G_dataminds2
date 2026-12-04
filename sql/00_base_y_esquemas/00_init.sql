/*
===============================================================================
Script 00 - Inicializacion del DW (base, esquemas y tablas de control)
===============================================================================
Proposito:
    1) Elimina la base 'DW_StoreSales' si existe y la crea de nuevo.
    2) Crea los esquemas: bronze, silver, gold y etl (control de cargas).
    3) Crea las tablas de control: etl.log_carga (bitacora y cifras de
       control) y etl.rechazos (filas invalidas registradas en Plata).

Parametros: ninguno.

ADVERTENCIA:
    DROP DATABASE borra TODA la base y su contenido. No ejecutar sobre una
    base con datos que se quieran conservar.

Orden del proyecto: 00 -> 01_bronze -> 02_silver -> 03_gold
===============================================================================
*/

USE master;
GO

IF EXISTS (SELECT 1 FROM sys.databases WHERE name = 'DW_StoreSales')
BEGIN
    ALTER DATABASE DW_StoreSales SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE DW_StoreSales;
END;
GO

CREATE DATABASE DW_StoreSales;
GO

USE DW_StoreSales;
GO

CREATE SCHEMA bronze;   -- datos crudos, tal cual el origen
GO
CREATE SCHEMA silver;   -- datos limpios y estandarizados
GO
CREATE SCHEMA gold;     -- modelo estrella listo para el negocio
GO
CREATE SCHEMA etl;      -- control de cargas (bitacora y rechazos)
GO

/* ---------------------------------------------------------------------------
   etl.log_carga: una fila por tabla cargada en cada ejecucion.
   Guarda filas leidas / rechazadas / cargadas y sumas de control.
   --------------------------------------------------------------------------- */
CREATE TABLE etl.log_carga (
    log_id            INT IDENTITY(1,1) CONSTRAINT PK_etl_log_carga PRIMARY KEY,
    lote_id           UNIQUEIDENTIFIER  NOT NULL,   -- agrupa una corrida completa
    capa              NVARCHAR(10)      NOT NULL,   -- bronze / silver / gold
    procedimiento     NVARCHAR(128)     NOT NULL,
    tabla_destino     NVARCHAR(128)     NOT NULL,
    inicio            DATETIME2(3)      NOT NULL,
    fin               DATETIME2(3)      NULL,
    duracion_ms       INT               NULL,
    filas_leidas      BIGINT            NULL,
    filas_rechazadas  BIGINT            NULL,
    filas_cargadas    BIGINT            NULL,
    suma_origen       DECIMAL(18,2)     NULL,       -- ej. suma de sales
    suma_destino      DECIMAL(18,2)     NULL,
    estado            NVARCHAR(10)      NOT NULL
        CONSTRAINT CK_etl_log_estado CHECK (estado IN ('EN CURSO','OK','ERROR')),
    mensaje           NVARCHAR(1000)    NULL
);
GO

CREATE INDEX IX_etl_log_carga_lote ON etl.log_carga (lote_id);
GO

/* ---------------------------------------------------------------------------
   etl.rechazos: filas invalidas descartadas en Plata, con regla y motivo.
   --------------------------------------------------------------------------- */
CREATE TABLE etl.rechazos (
    rechazo_id      BIGINT IDENTITY(1,1) CONSTRAINT PK_etl_rechazos PRIMARY KEY,
    lote_id         UNIQUEIDENTIFIER NOT NULL,
    capa            NVARCHAR(10)     NOT NULL,
    tabla_origen    NVARCHAR(128)    NOT NULL,
    regla           NVARCHAR(100)    NOT NULL,
    clave_registro  NVARCHAR(200)    NULL,
    detalle         NVARCHAR(1000)   NULL,
    fecha_registro  DATETIME2(3)     NOT NULL CONSTRAINT DF_etl_rechazos_fecha DEFAULT SYSDATETIME()
);
GO

CREATE INDEX IX_etl_rechazos_lote ON etl.rechazos (lote_id);
GO

/* Confirmacion */
SELECT s.name AS esquema, t.name AS tabla
FROM sys.schemas s
    LEFT JOIN sys.tables t ON t.schema_id = s.schema_id
WHERE s.name IN ('bronze', 'silver', 'gold', 'etl')
ORDER BY s.name, t.name;
GO