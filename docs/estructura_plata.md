# Estructura de la capa Plata (DW_StoreSales, esquema silver)

Todas las tablas tienen además `dwh_create_date DATETIME2 NOT NULL` (fecha de ingreso al DW, la llena la base).
Plata **no declara PK ni FK** (el modelo con claves se construye en Oro). Las claves de abajo son lógicas y están verificadas.

| Tabla | Columna | Tipo | Nulo | Clave / nota |
|---|---|---|---|---|
| silver.fav_stores (54 filas) | store_nbr | INT | No | Clave natural, única |
| | city | NVARCHAR(100) | No | |
| | state | NVARCHAR(100) | No | |
| | type | NVARCHAR(10) | No | A, B, C, D, E |
| | cluster | INT | No | 17 valores |
| silver.fav_oil (1.218 filas) | date | DATE | No | Clave natural, única |
| | dcoilwtico | DECIMAL(10,3) | Sí | NULL = sin cotización (43 casos) |
| silver.fav_holidays_events (350 filas) | date | DATE | No | |
| | type | NVARCHAR(50) | No | Holiday, Event, Additional, Transfer, Bridge, Work Day |
| | locale | NVARCHAR(50) | No | National, Regional, Local |
| | locale_name | NVARCHAR(100) | No | |
| | description | NVARCHAR(200) | No | |
| | transferred | BIT | No | 1 = feriado movido a otra fecha (12 filas) |
| | | | | Sin clave simple: (date, type, locale, locale_name) se repite el 2016-05-08 (dos eventos distintos) |
| silver.fav_transactions (83.488 filas) | date | DATE | No | Clave natural (date, store_nbr) |
| | store_nbr | INT | No | FK lógica a fav_stores |
| | transactions | INT | No | Todas > 0 |
| silver.fav_train (3.000.888 filas) | id | INT | No | Única |
| | date | DATE | No | Rango 2013-01-01 a 2017-08-15 |
| | store_nbr | INT | No | FK lógica a fav_stores |
| | family | NVARCHAR(50) | No | 33 familias (una se llama "LIQUOR,WINE,BEER") |
| | sales | DECIMAL(18,3) | No | Con decimales en 462.110 filas (productos por peso) |
| | onpromotion | INT | No | Cantidad de productos en promoción |
| | | | | Grano: (date, store_nbr, family) único |

Relaciones lógicas: fav_train.store_nbr y fav_transactions.store_nbr -> fav_stores.store_nbr.
Las fechas de train, transactions, oil y holidays se enlazarán con la dimensión de fechas de Oro.