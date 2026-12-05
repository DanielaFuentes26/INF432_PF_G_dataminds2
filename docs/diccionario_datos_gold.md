# Diccionario de datos — Capa Oro (sección 4.4)

DW_StoreSales · DataMinds2 · Rol B. Dimensiones basadas en el DDL ejecutado y el procedimiento de carga corregido. PK = clave primaria; UQ = unicidad. Los hechos se documentan según el DDL de la rama del rol A y las cifras de carga y verificación local del 05/12/2026. FK = clave foránea.

## gold.dim_fecha (16 columnas, 2.193 filas)

| Campo | Tipo SQL | Nulo | Clave / significado y origen |
|---|---|:---:|---|
| fecha_key | INT | No | PK; AAAAMMDD; -1 desconocido |
| fecha | DATE | Sí | UQ; fecha calendario generado |
| anio | SMALLINT | Sí | Año calendario |
| semestre | TINYINT | Sí | 1 o 2 |
| trimestre | TINYINT | Sí | 1 a 4 |
| mes | TINYINT | Sí | 1 a 12 |
| nombre_mes | NVARCHAR(20) | Sí | Nombre en español |
| semana_iso | TINYINT | Sí | Semana ISO, 1 a 53; combinar con inicio_semana para agrupar sin confundir años ISO |
| inicio_semana | DATE | Sí | Lunes de la semana |
| dia | TINYINT | Sí | Día del mes |
| dia_semana | TINYINT | Sí | Lunes=1, domingo=7 |
| nombre_dia | NVARCHAR(20) | Sí | Nombre del día en español |
| es_fin_semana | BIT | Sí | Sábado/domingo=1 |
| tiene_datos_ventas | BIT | Sí | Existe fecha en silver.fav_train, no implica ventas positivas |
| es_feriado_nacional | BIT | Sí | Existe Holiday, Transfer, Additional o Bridge nacional no trasladado en silver.fav_holidays_events |
| dwh_create_date | DATETIME2 | No | Fecha de inserción, DEFAULT SYSDATETIME() |

Clave de negocio: fecha. Calendario 2012–2017; SCD1 de atributos. Para miembro -1, los atributos de negocio quedan NULL. El precio del petróleo se retiró de esta dimensión el 04/12/2026; las medidas se almacenan exclusivamente en `gold.fact_petroleo`.

## gold.dim_tienda (8 columnas, 55 filas)

| Campo | Tipo SQL | Nulo | Clave / significado y origen |
|---|---|:---:|---|
| tienda_key | INT IDENTITY(1,1) | No | PK sustituta; -1 reservado |
| store_nbr | INT | No | UQ; identificador natural de silver.fav_stores |
| city | NVARCHAR(100) | No | Ciudad de silver.fav_stores |
| state | NVARCHAR(100) | No | Estado/provincia de silver.fav_stores |
| type | NVARCHAR(10) | No | Tipo de tienda de origen |
| cluster | INT | No | Agrupación original de tiendas, no K-means propio |
| fecha_primera_venta | DATE | Sí | MIN(date) de silver.fav_train con sales > 0, por tienda |
| dwh_create_date | DATETIME2 | No | Fecha de inserción, DEFAULT SYSDATETIME() |

Clave de negocio: store_nbr. SCD1. Miembro -1: store_nbr y cluster=-1, city/state=Desconocido, type=?, fecha_primera_venta=NULL.

## gold.dim_familia (3 columnas, 34 filas)

| Campo | Tipo SQL | Nulo | Clave / significado y origen |
|---|---|:---:|---|
| familia_key | INT IDENTITY(1,1) | No | PK sustituta; -1 reservado |
| family | NVARCHAR(50) | No | UQ; DISTINCT family de silver.fav_train |
| dwh_create_date | DATETIME2 | No | Fecha de inserción, DEFAULT SYSDATETIME() |

Clave de negocio: family; catálogo incremental sin histórico de cambios. Miembro -1: family=Desconocido. No representa SKU.

## gold.dim_promocion (4 columnas, 3 filas)

| Campo | Tipo SQL | Nulo | Clave / significado y origen |
|---|---|:---:|---|
| promocion_key | INT | No | PK controlada: -1, 0, 1 |
| tiene_promocion | BIT | Sí | UQ; NULL desconocido, 0 sin promoción, 1 con promoción |
| descripcion | NVARCHAR(50) | No | Descripción del catálogo |
| dwh_create_date | DATETIME2 | No | Fecha de inserción, DEFAULT SYSDATETIME() |

Catálogo fijo con actualización SCD1 de descripciones. Mapeo implementado: CASE WHEN onpromotion > 0 THEN 1 ELSE 0 END. La clave -1 está reservada en la dimensión, pero el procedimiento actual no la asigna a promoción. Mantener la cantidad original onpromotion como medida del hecho.

## gold.dim_evento (7 columnas, 114 filas)

| Campo | Tipo SQL | Nulo | Clave / significado y origen |
|---|---|:---:|---|
| evento_key | INT IDENTITY(1,1) | No | PK sustituta; -1 reservado |
| type | NVARCHAR(50) | No | Tipo de evento de silver.fav_holidays_events |
| locale | NVARCHAR(50) | No | Ámbito nacional/regional/local |
| locale_name | NVARCHAR(100) | No | Nombre del ámbito |
| description | NVARCHAR(200) | No | Descripción del evento |
| transferred | BIT | No | 1 si el feriado fue trasladado |
| dwh_create_date | DATETIME2 | No | Fecha de inserción, DEFAULT SYSDATETIME() |

Clave de negocio y UQ compuesta: type, locale, locale_name, description, transferred. Catálogo incremental sin SCD2. Miembro -1: textos Desconocido y transferred=0. La fecha no pertenece a la dimensión sino al hecho de eventos. 113 combinaciones distintas de atributos más desconocido, no 350 fechas-eventos.

## gold.fact_ventas (7 columnas; 3.000.888 filas verificadas localmente)

| Campo | Tipo SQL | Nulo | Clave / significado y origen |
|---|---|:---:|---|
| fecha_key | INT | No | PK parcial, FK dim_fecha |
| tienda_key | INT | No | PK parcial, FK dim_tienda |
| familia_key | INT | No | PK parcial, FK dim_familia |
| promocion_key | INT | No | FK dim_promocion; 1 si onpromotion > 0, si no 0 |
| sales | DECIMAL(18,3) | No | Cantidad vendida, unidades o kg, silver.fav_train.sales |
| onpromotion | INT | No | Cantidad de productos en promoción; no son ventas promocionadas |
| dwh_create_date | DATETIME2 | No | DEFAULT SYSDATETIME() |

PK (fecha_key, tienda_key, familia_key). Índices IX_fact_ventas_tienda y IX_fact_ventas_familia. Fuente: silver.fav_train. Suma de ventas reportada: 1.073.644.952,374 (conciliación local a tres decimales); no representa dinero.

## gold.fact_transacciones (4 columnas; 83.488 filas verificadas localmente)

| Campo | Tipo SQL | Nulo | Clave / significado y origen |
|---|---|:---:|---|
| fecha_key | INT | No | PK parcial, FK dim_fecha |
| tienda_key | INT | No | PK parcial, FK dim_tienda |
| transacciones | INT | No | Número de transacciones diarias, silver.fav_transactions.transactions |
| dwh_create_date | DATETIME2 | No | DEFAULT SYSDATETIME() |

PK (fecha_key, tienda_key). Índice IX_fact_transacciones_tienda. Total reportado: 141.478.945. No existe desglose por familia; no duplicar al unir con ventas.

## gold.fact_petroleo (5 columnas; 1.704 filas verificadas localmente)

| Campo | Tipo SQL | Nulo | Clave / significado y origen |
|---|---|:---:|---|
| fecha_key | INT | No | PK y FK dim_fecha |
| precio_cotizado | DECIMAL(10,3) | Sí | Cotización del día en silver.fav_oil.dcoilwtico |
| precio_ultimo_conocido | DECIMAL(10,3) | Sí | Última cotización no nula en fecha menor o igual al día |
| es_cotizado | BIT | No | 1 si hay precio cotizado, 0 en otro caso |
| dwh_create_date | DATETIME2 | No | DEFAULT SYSDATETIME() |

PK (fecha_key). Rango reportado 2013-01-01 a 2017-08-31, inclusivo. 1.175 cotizaciones. El 2013-01-01 conserva NULL en ambos precios. No sumar precios como indicador de negocio; la suma cotizada de 79.564,38 es un control de conciliación reportado.

## gold.fact_eventos (4 columnas; 350 filas verificadas localmente)

| Campo | Tipo SQL | Nulo | Clave / significado y origen |
|---|---|:---:|---|
| fecha_key | INT | No | PK parcial, FK dim_fecha |
| evento_key | INT | No | PK parcial, FK dim_evento |
| cantidad | INT | No | Contador de ocurrencia, DEFAULT 1; la carga inserta 1 |
| dwh_create_date | DATETIME2 | No | DEFAULT SYSDATETIME() |

PK (fecha_key, evento_key). Índice IX_fact_eventos_evento. Fuente: silver.fav_holidays_events. Los atributos de ámbito y traslado están en dim_evento. La aplicación por tienda se resolverá en una vista agregada, no en este hecho.

## Resumen de integridad y carga

Cinco dimensiones (38 columnas, 2.399 filas verificadas localmente) y cuatro hechos (20 columnas, 3.086.430 filas verificadas localmente). Los hechos se truncan y recargan con gold.load_hechos; el DDL puede eliminarlos y recrearlos. Las dimensiones mantienen sus claves. Los cuatro hechos se comprobaron en la instancia local de B mediante gold.load_gold y 05_verificacion_hechos.sql; el merge oficial del rol A a main no está confirmado. Fuentes: scripts 01, 02, 03, 04, 08, 09 e informe de avance de A del 05/12/2026.

## Evidencia de integración local — 05/12/2026

Rama local `integracion/rol-b-local`, SQL Server `SQLEXPRESS2025`, base `DW_StoreSales`. Se ejecutó `gold.load_gold` y luego `05_verificacion_hechos.sql`. Lote `B4CB3D2E-A03B-413F-A2E5-F73B18D00DD3`.

| Hecho | Filas cargadas | Suma de control | Estado |
|---|---:|---:|---|
| fact_ventas | 3.000.888 | 1.073.644.952,374 | OK |
| fact_transacciones | 83.488 | 141.478.945 | OK |
| fact_petroleo | 1.704 | 79.564,38 (cotizaciones, según bitácora) | OK |
| fact_eventos | 350 | 350 (ocurrencias, según bitácora) | OK |
| Total | 3.086.430 | No aplica | OK |

Diferencias Plata/Oro de ventas y transacciones: 0,000. Eventos: 350 filas en ambas capas. Cero claves desconocidas reportadas por la carga. Petróleo: 1.175 días cotizados y un día sin ningún precio. La carga de hechos reportó 40.251 ms y cero tablas con error. Fuente: salida de terminal del rol B del 05/12/2026. No se ha probado aquí una reconstrucción desde base vacía.

## Tablas de resultados de minería — 05/12/2026

Fuente del esquema: `sql/03_gold/07_resultados_mineria.sql`. Los datos proceden de los CSV generados por los notebooks sobre Oro y se cargan mediante `mineria/guardar_resultados_oro.py`. La corrida de referencia es `rol_b_20170815_v1`. Estas tablas de resultados no son hechos operacionales adicionales.

### gold.resultado_pronosticos (8 columnas; 416 filas)

| Campo | Tipo SQL | Nulo | Clave / significado |
|---|---|:---:|---|
| corrida | VARCHAR(50) | No | PK parcial; identificador de corrida |
| modelo | VARCHAR(40) | No | PK parcial; modelo o referencia estacional |
| fase | VARCHAR(10) | No | PK parcial; prueba o futuro |
| fecha_key | INT | No | PK parcial, FK dim_fecha |
| y_real | DECIMAL(19,6) | Sí | Venta real; solo en prueba |
| yhat | DECIMAL(19,6) | No | Cantidad pronosticada |
| yhat_lower | DECIMAL(19,6) | Sí | Límite inferior nominal del intervalo |
| yhat_upper | DECIMAL(19,6) | Sí | Límite superior nominal del intervalo |

PK (corrida, modelo, fase, fecha_key). 360 filas de prueba (90 por cada uno de cuatro modelos/referencias) y 56 futuras (28 por ARIMA optimizado y Prophet). La referencia estacional no tiene intervalos; ambos límites son NULL. No sumar distintas alternativas del mismo día. Los valores reales se repiten por modelo en prueba; no deben sumarse entre modelos.

### gold.resultado_metricas (9 columnas; 4 filas)

| Campo | Tipo SQL | Nulo | Clave / significado |
|---|---|:---:|---|
| corrida | VARCHAR(50) | No | PK parcial |
| modelo | VARCHAR(40) | No | PK parcial |
| desde | DATE | No | Inicio de prueba |
| hasta | DATE | No | Fin de prueba |
| n_prueba | INT | No | Observaciones de prueba |
| mae | DECIMAL(19,6) | No | Error absoluto medio |
| rmse | DECIMAL(19,6) | No | Raíz del error cuadrático medio |
| mape_pct | DECIMAL(19,6) | No | Error porcentual absoluto medio, en puntos porcentuales |
| seleccionado | BIT | No | 1 para menor RMSE observado |

PK (corrida, modelo). Periodo común 2017-05-18 a 2017-08-15; 90 observaciones por modelo. Seleccionado: ARIMA optimizado. MAPE excluye observaciones reales iguales a cero.

### gold.resultado_segmentacion (11 columnas; 54 filas)

| Campo | Tipo SQL | Nulo | Clave / significado |
|---|---|:---:|---|
| corrida | VARCHAR(50) | No | PK parcial |
| tienda_key | INT | No | PK parcial, FK dim_tienda |
| segmento | INT | No | Etiqueta de segmento, renumerada por promedio de ventas |
| k_elegido | INT | No | Número de segmentos seleccionado |
| desde | DATE | No | Inicio del periodo común |
| hasta | DATE | No | Fin del periodo común |
| ventas_promedio_diario | DECIMAL(19,6) | No | Media de cantidades diarias vendidas |
| coef_variacion_ventas | DECIMAL(19,9) | No | Desviación estándar de ventas diarias / media |
| proporcion_ventas_filas_con_promocion | DECIMAL(19,9) | No | Fracción de ventas en filas con onpromotion positivo, 0 a 1 |
| ventas_por_transaccion | DECIMAL(19,6) | No | Cantidades vendidas en días con transacciones / total de transacciones |
| silhouette_individual | DECIMAL(19,9) | No | Silhouette de la tienda, -1 a 1 |

PK (corrida, tienda_key). Periodo 2017-04-20 a 2017-08-15. K=7. La etiqueta no es el cluster de origen ni un nivel ordinal de riesgo. No confundir ventas por transacción con importe monetario del ticket.

### gold.resultado_evaluacion_kmeans (9 columnas; 4 filas)

| Campo | Tipo SQL | Nulo | Clave / significado |
|---|---|:---:|---|
| corrida | VARCHAR(50) | No | PK parcial |
| k | INT | No | PK parcial; candidato 3, 5, 7 o 9 |
| inercia | DECIMAL(19,9) | No | Suma de distancias cuadráticas a centroides |
| silhouette | DECIMAL(19,9) | No | Silhouette media de la solución |
| davies_bouldin | DECIMAL(19,9) | No | Índice de Davies-Bouldin |
| min_tiendas | INT | No | Tamaño del menor segmento |
| max_tiendas | INT | No | Tamaño del mayor segmento |
| silhouette_media_cv | DECIMAL(19,9) | Sí | Media de silhouette en validación cruzada |
| seleccionado | BIT | No | 1 para K seleccionado por regla de silhouette y tamaño mínimo |

PK (corrida, k). K=7 seleccionado; K=9 excluido por segmento unitario. Las cuatro tablas suman 478 filas en la corrida validada. La recarga de esa misma corrida mantuvo los conteos.
