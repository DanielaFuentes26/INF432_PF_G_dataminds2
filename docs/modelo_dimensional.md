# Modelo dimensional de la capa Oro

**Proyecto:** INF432 – DataMinds2 | Corporación Favorita  
**Base de datos:** DW_StoreSales | **Responsable:** Rol B  
**Estado:** dimensiones implementadas y ajustadas en main; hechos del rol A integrados y validados localmente en integracion/rol-b-local el 05/12/2026. El merge oficial de los hechos a main no está confirmado.

## 1. Alcance y grano (sección 4.3 del informe)

Oro consume datos de Plata. La tabla principal representa una fila por fecha, tienda y familia de productos. No se dispone de detalle por SKU, precio de venta, costo ni existencias. `sales` expresa cantidad vendida (puede contener decimales); no representa ingresos monetarios.

| Hecho implementado | Grano | Origen en Plata | Filas de origen |
|---|---|---|---:|
| fact_ventas | Fecha, tienda, familia | silver.fav_train | 3.000.888 |
| fact_transacciones | Fecha, tienda | silver.fav_transactions | 83.488 |
| fact_petroleo | Un día calendario, 2013-01-01 a 2017-08-31 | silver.fav_oil | 1.218 |
| fact_eventos | Fecha-evento (ocurrencia de origen) | silver.fav_holidays_events | 350 |

Las cifras de la tabla anterior corresponden al origen. El rol A reportó 1.704 filas de petróleo (1.175 cotizaciones), 350 de eventos, 83.488 de transacciones y 3.000.888 de ventas en Oro. El DDL revisado define PK compuestas según el grano (fecha sola para petróleo) y FK hacia las dimensiones. El grano de eventos es fecha_key + evento_key; la carga reportada conserva las 350 ocurrencias. La carga conjunta y el script de verificación de hechos se ejecutaron correctamente en el entorno local del rol B el 05/12/2026. No se debe unir hechos en bruto de granos distintos: primero se agregan al grano común. Eventos múltiples por fecha no deben multiplicar ventas.

## 2. Diagrama de relaciones según DDL

Las relaciones corresponden al DDL de hechos consultado en origin/feature/rol-a-hechos.

```mermaid
erDiagram
    DIM_FECHA ||--o{ FACT_VENTAS : fecha_key
    DIM_TIENDA ||--o{ FACT_VENTAS : tienda_key
    DIM_FAMILIA ||--o{ FACT_VENTAS : familia_key
    DIM_PROMOCION ||--o{ FACT_VENTAS : promocion_key
    DIM_FECHA ||--o{ FACT_TRANSACCIONES : fecha_key
    DIM_TIENDA ||--o{ FACT_TRANSACCIONES : tienda_key
    DIM_FECHA ||--o| FACT_PETROLEO : fecha_key
    DIM_FECHA ||--o{ FACT_EVENTOS : fecha_key
    DIM_EVENTO ||--o{ FACT_EVENTOS : evento_key
```

Se implementó una constelación de hechos con dimensiones conformadas. El proceso principal utiliza un esquema estrella; no se normalizan ciudad, estado o tipo en dimensiones separadas. La promoción clasifica el hecho (0 sin productos promocionados; 1 con al menos uno), pero no modifica su grano. Se conserva `onpromotion` como cantidad, no como unidades vendidas con descuento.

## 3. Dimensiones implementadas

| Dimensión | Clave primaria | Clave de negocio | Carga comprobada |
|---|---|---|---:|
| gold.dim_fecha | fecha_key | fecha | 2.193 |
| gold.dim_tienda | tienda_key | store_nbr | 55 |
| gold.dim_familia | familia_key | family | 34 |
| gold.dim_promocion | promocion_key | tiene_promocion | 3 |
| gold.dim_evento | evento_key | type, locale, locale_name, description, transferred | 114 |
| Total | | | 2.399 |

Cada dimensión tiene un miembro desconocido -1. Las claves de tienda, familia y evento se generan con IDENTITY; fecha utiliza AAAAMMDD y promoción utiliza claves fijas. El procedimiento `gold.load_dimensiones` actualiza atributos de fecha y tienda (SCD1); promoción actualiza descripciones. Familia y evento insertan nuevas claves de negocio sin historizar cambios (no se implementó SCD2).

## 4. Reglas para minería

- Calendario: 2012-01-01 a 2017-12-31, 2.192 fechas reales y 1 miembro desconocido. Hay 1.684 días con registros de ventas; el intervalo observado es 2013-01-01 a 2017-08-15. No convertir los días no observados automáticamente en ceros; las cuatro fechas faltantes del 25 de diciembre deben tratarse explícitamente en la serie. Excluir semanas parciales de la comparación semanal o documentar su tratamiento.
- Tiendas: `fecha_primera_venta` es la primera venta positiva observada, no una fecha de apertura certificada. Excluir fechas anteriores al construir indicadores por tienda; conservar ceros observados posteriores.
- Petróleo: se elimina `precio_petroleo` de `gold.dim_fecha`. El rol A conserva exclusivamente en `gold.fact_petroleo` el precio cotizado (NULL cuando no exista cotización) y el último precio no nulo conocido hasta ese día (NULL si aún no existe). No imputar con cotizaciones futuras. La primera cotización histórica validada es 2013-01-02. Si se usa como regresor futuro, solo utilizar valores conocidos al emitir el pronóstico o escenarios explícitos. Las fechas de `silver.fav_oil` siguen contribuyendo a los límites del calendario.
- Feriados: excluir los trasladados del indicador nacional de la fecha original; considerar Holiday, Transfer, Additional y Bridge nacionales no trasladados. Los eventos regionales/locales requieren relacionar el ámbito con estado/ciudad; el indicador nacional no los representa. El rol B resolverá el efecto por tienda en una vista de minería, agregando las ocurrencias aplicables a una fila por fecha y tienda antes de unir con ventas; no se replicarán eventos por tienda en el hecho. Distinguir feriados efectivos de otros tipos de evento y validar el mapeo de ámbitos.
- En 2013, todas las ventas figuran sin promoción según el informe del rol A; no se ha confirmado si esto representa ausencia real de promociones o un cambio de registro. Evitar conclusiones causales y considerar 2014 en adelante para análisis promocional.
- El cluster original de tiendas es un atributo de origen, distinto de las etiquetas de K-means que se producirán después.

## 5. Diseño físico (sección 4.5)

Las cinco dimensiones tienen PK y restricciones UNIQUE sobre claves de negocio (incluida combinación de atributos para eventos). Las restricciones respaldan índices únicos; El DDL de hechos incluye índices no agrupados por tienda y familia en fact_ventas, por tienda en fact_transacciones y por evento en fact_eventos, además de los índices de PK. El rol A reportó pruebas de carga de 63,5 y 75,8 segundos; en el entorno local del rol B, gold.load_hechos reportó 40.251 ms en total (ventas 39.133 ms, transacciones 642 ms, petróleo 441 ms, eventos 22 ms). No incluye la carga previa de dimensiones. El procedimiento de dimensiones usa transacciones y manejo de errores. No se eliminan filas de dimensiones en la carga. El diccionario adjunto detalla las PK, FK e índices de los hechos.

## 6. Evidencia y pendientes

Dos cargas iniciales conservaron las 2.399 filas; los cinco miembros -1 fueron verificados. El script `08_verificacion_dimensiones.sql` reportó OK en las cinco claves estables tras el ajuste del 04/12/2026, conservó las 2.399 filas y confirmó que `dim_fecha` ya no contiene `precio_petroleo` (16 columnas). El control anterior de imputación se traslada al rol A. La carga integrada `gold.load_gold`, a cargo de A, llama primero a `gold.load_dimensiones` y después a `gold.load_hechos` con el mismo lote_id según el script 09; la prueba conjunta local del 05/12/2026 terminó sin errores, con lote B4CB3D2E-A03B-413F-A2E5-F73B18D00DD3. Las cifras ETL iniciales fueron 2.394 miembros de negocio procesados por corrida, cero rechazos reportados; el -1 no se incluye. Duraciones de las dos primeras corridas: 6.244 y 6.340 ms. No son tiempos individuales por dimensión.

Pendiente: verificar de nuevo la estabilidad y los conteos dimensionales después de la carga conjunta, confirmar el merge oficial de hechos a main, generar diagrama físico en SSMS/Power BI, integrar ejecutar_todo.sql, comprobar reconstrucción desde cero y confirmar con el docente la discrepancia de cantidades (rúbrica: mínimo 1 hecho y 4 dimensiones; Anexo B: 5–10 hechos y 12–15 dimensiones). El modelo actual de cuatro hechos y cinco dimensiones no cumple el rango del Anexo B. No se añaden entidades artificiales sin acordar el alcance.

**Referencias internas:** docs/estructura_plata.md; docs/reglas_limpieza_plata.md; sql/03_gold/01_ddl_dimensiones.sql; sql/03_gold/02_sp_load_dimensiones.sql; sql/03_gold/08_verificacion_dimensiones.sql; resultados de consola del rol B del 04/12/2026.

**Fuentes de hechos:** sql/03_gold/03_ddl_hechos.sql, 04_sp_load_hechos.sql y 09_sp_load_gold.sql consultados en la rama del rol A; informe de avance del 05/12/2026.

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

## 7. Extensión analítica: resultados de minería — 05/12/2026

Las seis vistas `vw_ventas_tienda`, `vw_ventas_familia`, `vw_ventas_diarias`, `vw_eventos_tienda`, `vw_mineria_forecast` y `vw_mineria_clustering` ya fueron implementadas y verificadas localmente mediante `06_vistas_mineria.sql` y `00_verificacion_vistas_mineria.sql`. La vista de eventos agrega al grano fecha-tienda antes de combinar medidas. La serie de pronóstico conserva días no observados como NULL; el tratamiento de entrenamiento se hace en Python. La segmentación compara las 54 tiendas durante el mismo periodo.

Las tablas de resultados se añaden al esquema gold como una extensión analítica, no alteran el grano de los cuatro hechos existentes:

```mermaid
erDiagram
    DIM_FECHA ||--o{ RESULTADO_PRONOSTICOS : fecha_key
    DIM_TIENDA ||--o{ RESULTADO_SEGMENTACION : tienda_key
    RESULTADO_PRONOSTICOS {
        string corrida PK
        string modelo PK
        string fase PK
        int fecha_key PK,FK
    }
    RESULTADO_METRICAS {
        string corrida PK
        string modelo PK
    }
    RESULTADO_SEGMENTACION {
        string corrida PK
        int tienda_key PK,FK
    }
    RESULTADO_EVALUACION_KMEANS {
        string corrida PK
        int k PK
    }
```

Las tablas de métricas y evaluación K-means no tienen FK a los hechos; se filtran por corrida y por modelo o K según corresponda. No relacionar directamente las tablas de resultados entre sí por corrida sin considerar cardinalidad. Power BI puede consumir estas tablas y las dimensiones conformadas con filtros de corrida, modelo y fase; para pronóstico nacional no se debe inventar una desagregación por tienda o familia. Las cantidades de venta no son ingresos.

La carga de 478 filas fue comprobada y reejecutada sin aumento de registros. Se conserva la distinción entre el modelo operacional (cuatro hechos, cinco dimensiones) y los resultados derivados; las cuatro tablas nuevas no resuelven automáticamente los rangos del Anexo B. El merge de A y la reconstrucción completa siguen pendientes. La metodología y la ejecución se detallan en `docs/mineria_rol_b.md`.
