/*
===============================================================================
Script 03 - DDL de hechos de la capa Oro (4 tablas de hechos)
===============================================================================
Proyecto: INF432 - DataMinds2 | Rol A - Ingenieria de datos
Requiere: 01_ddl_dimensiones.sql ejecutado antes (las FK apuntan a las dimensiones).

Hechos y grano:
    gold.fact_ventas         una fila por fecha, tienda y familia       (3.000.888)
    gold.fact_transacciones  una fila por fecha y tienda                (83.488)
    gold.fact_petroleo       una fila por dia con cotizacion posible    (1.704)
    gold.fact_eventos        una fila por fecha y evento (sin medida)   (350)

Diseno:
    - La clave primaria es el grano: impide filas repetidas.
    - Claves foraneas a las dimensiones; -1 = miembro desconocido.
    - Indices sobre las claves foraneas que se usan para filtrar y unir.
    - Los hechos son derivados (se reconstruyen desde Plata): el script los
      elimina y recrea. Las dimensiones NO se tocan, para no cambiar sus claves.
===============================================================================
*/
USE DW_StoreSales;
GO

IF OBJECT_ID('gold.fact_ventas', 'U') IS NOT NULL DROP TABLE gold.fact_ventas;
IF OBJECT_ID('gold.fact_transacciones', 'U') IS NOT NULL DROP TABLE gold.fact_transacciones;
IF OBJECT_ID('gold.fact_petroleo', 'U') IS NOT NULL DROP TABLE gold.fact_petroleo;
IF OBJECT_ID('gold.fact_eventos', 'U') IS NOT NULL DROP TABLE gold.fact_eventos;
GO

CREATE TABLE gold.fact_ventas (
    fecha_key        INT           NOT NULL,
    tienda_key       INT           NOT NULL,
    familia_key      INT           NOT NULL,
    promocion_key    INT           NOT NULL,
    sales            DECIMAL(18,3) NOT NULL,   -- ventas (unidades o kg)
    onpromotion      INT           NOT NULL,   -- productos en promocion ese dia
    dwh_create_date  DATETIME2     NOT NULL DEFAULT SYSDATETIME(),
    CONSTRAINT PK_fact_ventas PRIMARY KEY (fecha_key, tienda_key, familia_key),
    CONSTRAINT FK_fact_ventas_fecha     FOREIGN KEY (fecha_key)     REFERENCES gold.dim_fecha (fecha_key),
    CONSTRAINT FK_fact_ventas_tienda    FOREIGN KEY (tienda_key)    REFERENCES gold.dim_tienda (tienda_key),
    CONSTRAINT FK_fact_ventas_familia   FOREIGN KEY (familia_key)   REFERENCES gold.dim_familia (familia_key),
    CONSTRAINT FK_fact_ventas_promocion FOREIGN KEY (promocion_key) REFERENCES gold.dim_promocion (promocion_key)
);
CREATE INDEX IX_fact_ventas_tienda  ON gold.fact_ventas (tienda_key);
CREATE INDEX IX_fact_ventas_familia ON gold.fact_ventas (familia_key);
GO

CREATE TABLE gold.fact_transacciones (
    fecha_key        INT       NOT NULL,
    tienda_key       INT       NOT NULL,
    transacciones    INT       NOT NULL,       -- numero de transacciones del dia
    dwh_create_date  DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    CONSTRAINT PK_fact_transacciones PRIMARY KEY (fecha_key, tienda_key),
    CONSTRAINT FK_fact_transacciones_fecha  FOREIGN KEY (fecha_key)  REFERENCES gold.dim_fecha (fecha_key),
    CONSTRAINT FK_fact_transacciones_tienda FOREIGN KEY (tienda_key) REFERENCES gold.dim_tienda (tienda_key)
);
CREATE INDEX IX_fact_transacciones_tienda ON gold.fact_transacciones (tienda_key);
GO

CREATE TABLE gold.fact_petroleo (
    fecha_key               INT           NOT NULL,
    precio_cotizado         DECIMAL(10,3) NULL,      -- NULL = ese dia no hubo cotizacion
    precio_ultimo_conocido  DECIMAL(10,3) NULL,      -- ultimo precio hasta ese dia (sin usar datos futuros)
    es_cotizado             BIT           NOT NULL,
    dwh_create_date         DATETIME2     NOT NULL DEFAULT SYSDATETIME(),
    CONSTRAINT PK_fact_petroleo PRIMARY KEY (fecha_key),
    CONSTRAINT FK_fact_petroleo_fecha FOREIGN KEY (fecha_key) REFERENCES gold.dim_fecha (fecha_key)
);
GO

CREATE TABLE gold.fact_eventos (
    fecha_key        INT       NOT NULL,
    evento_key       INT       NOT NULL,
    cantidad         INT       NOT NULL DEFAULT 1,   -- hecho sin medida: cuenta la ocurrencia
    dwh_create_date  DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    CONSTRAINT PK_fact_eventos PRIMARY KEY (fecha_key, evento_key),
    CONSTRAINT FK_fact_eventos_fecha  FOREIGN KEY (fecha_key)  REFERENCES gold.dim_fecha (fecha_key),
    CONSTRAINT FK_fact_eventos_evento FOREIGN KEY (evento_key) REFERENCES gold.dim_evento (evento_key)
);
CREATE INDEX IX_fact_eventos_evento ON gold.fact_eventos (evento_key);
GO

SELECT t.name AS tabla,
       (SELECT COUNT(*) FROM sys.columns c WHERE c.object_id = t.object_id) AS columnas,
       (SELECT COUNT(*) FROM sys.foreign_keys f WHERE f.parent_object_id = t.object_id) AS claves_foraneas,
       (SELECT COUNT(*) FROM sys.indexes i WHERE i.object_id = t.object_id AND i.type > 0) AS indices
FROM sys.tables t
WHERE SCHEMA_NAME(t.schema_id) = 'gold' AND t.name LIKE 'fact[_]%'
ORDER BY t.name;
GO