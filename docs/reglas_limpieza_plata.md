# Reglas de limpieza de la capa Plata

Procedimiento: `silver.load_silver` (sql/02_silver/02_sp_load_silver.sql).
Cada fila de Bronce se clasifica: válida (pasa a Plata) o rechazada (se registra en `etl.rechazos`). Control: leídas = cargadas + rechazadas.

| Tabla | Regla | Resultado medido |
|---|---|---|
| fav_stores | TRIM; rechaza store_nbr nulo, atributos vacíos o duplicado de store_nbr | 54 leídas, 54 cargadas, 0 rechazadas |
| fav_oil | Rechaza fecha nula o duplicada; precio <= 0 pasa a NULL; los NULL se conservan (no se imputan en Plata) | 1.218 / 1.218 / 0; 43 NULL conservados |
| fav_holidays_events | TRIM; transferred 'True'/'False' a BIT; rechaza atributos vacíos y filas exactamente duplicadas | 350 / 350 / 0 (la llave repetida del 2016-05-08 son dos eventos distintos) |
| fav_transactions | Rechaza nulos, transacciones <= 0, tienda inexistente y duplicado (fecha, tienda) | 83.488 / 83.488 / 0 |
| fav_train | TRIM en family; rechaza nulos, ventas o promoción negativas, tienda inexistente y duplicado (fecha, tienda, familia) | 3.000.888 / 3.000.888 / 0 |

Cifras de control: suma de sales en Bronce = Plata = 1.073.644.952,37; suma de transactions = 141.478.945,00. Dos corridas seguidas dan los mismos resultados (carga re-ejecutable).

## Hallazgos que se resuelven en Oro (no en Plata)
1. **Fechas faltantes en train:** 25-dic de 2013, 2014, 2015 y 2016 (no hay filas). No se inventan; la dimensión de fechas debe incluirlas.
2. **Tiendas con apertura tardía** (36, 53, 20, 29, 21, 42, 22, 52): tienen filas con ventas 0 antes de abrir. Guardar `fecha_primera_venta` en la dimensión de tienda y excluir esos días en las vistas de minería.
3. **7.330 tienda-día con ventas 0:** se conservan; pueden ser cierres.
4. **Petróleo (oil):** 43 NULL y 481 fechas de train sin fila. Rellenar en la dimensión de fechas con el último precio conocido; para el primer día (sin dato previo), usar el siguiente.
5. **Feriados:** transferred = 1 significa que el feriado oficial se movió y NO se celebra ese día; el día real aparece en la fila de tipo Transfer. Hay 31 fechas con varios eventos (por ejemplo 2016-05-08: Día de la Madre y Terremoto Manabí), así que la dimensión de fechas debe consolidar una fila por fecha.
6. **Ventas con decimales:** son productos que se venden por peso; no se redondean.