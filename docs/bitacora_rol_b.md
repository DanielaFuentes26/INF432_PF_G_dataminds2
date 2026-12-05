# Bitácora de avance – Rol B

**Proyecto:** Sistema de soporte a la toma de decisiones para Corporación Favorita.

**Materia:** INF432 – Sistemas para el Soporte a la Toma de Decisiones.

**Grupo:** DataMinds2.

**Rol:** Modelador y minería de datos.

## 1. Preparación del entorno

Se preparó el entorno de desarrollo utilizando Microsoft SQL Server 2025 Express, Python 3.13, Antigravity, Git y GitHub.

Inicialmente se identificó una incompatibilidad entre el respaldo proporcionado por el responsable de las capas Bronce y Plata y la versión instalada de SQL Server 2022. Para resolver este inconveniente se instaló SQL Server 2025 en una instancia independiente denominada SQLEXPRESS2025.

## 2. Restauración de la base de datos

Se restauró correctamente la base de datos DW_StoreSales y se verificó la existencia de los esquemas bronze, silver, gold y etl.

Las cifras de control de la capa Plata fueron:

| Tabla | Registros |
|---|---:|
| fav_train | 3.000.888 |
| fav_stores | 54 |
| fav_oil | 1.218 |
| fav_holidays_events | 350 |
| fav_transactions | 83.488 |
| Total | 3.085.998 |

## 3. Conexión con Python

Se estableció una conexión entre Python y SQL Server utilizando la biblioteca pyodbc y Microsoft ODBC Driver 17. La consulta de verificación devolvió 3.000.888 registros de la tabla silver.fav_train.

También se comprobó la importación de las bibliotecas Prophet, pmdarima, pandas y scikit-learn.

## 4. Diseño de la capa Oro

Se propone la construcción de un modelo dimensional cuyo proceso principal corresponde al análisis de ventas. El grano de la tabla de hechos principal será una fila por fecha, tienda y familia de productos.

Inicialmente se plantean las dimensiones fecha, tienda, familia, promoción y evento. El diseño incorpora claves primarias, claves sustitutas y restricciones de unicidad.

La implementación y sus resultados serán registrados conforme se ejecuten los scripts correspondientes.
## 5. Creación de las dimensiones de la capa Oro

**Fecha: 04/12/2026**

Se implementó el script `01_ddl_dimensiones.sql`, responsable de crear las estructuras del modelo dimensional de la capa Oro.

Inicialmente se presentó un inconveniente debido a que el archivo SQL se encontraba vacío. El problema fue solucionado incorporando el código correspondiente, guardando el archivo y ejecutándolo mediante SQLCMD.

Se verificó la creación de las siguientes dimensiones:

| Dimensión | Cantidad de columnas |
|---|---:|
| dim_fecha | 17 |
| dim_tienda | 8 |
| dim_familia | 3 |
| dim_promocion | 4 |
| dim_evento | 7 |

Las cinco dimensiones fueron verificadas mediante consultas SQL y una conexión desde Python utilizando pyodbc.

Las estructuras incorporan claves primarias, claves sustitutas, restricciones de unicidad y campos de auditoría.

La siguiente actividad corresponde a la carga de las dimensiones desde la capa Plata, incorporando miembros desconocidos, actualización SCD tipo 1 y cifras de control.

## 6. Carga de dimensiones de la capa Oro

Se desarrolló e implementó el procedimiento almacenado `gold.load_dimensiones`, mediante el script `02_sp_load_dimensiones.sql`.

El procedimiento obtiene información de la capa Plata y genera las dimensiones necesarias para el análisis de ventas, establecimientos comerciales, familias de productos, promociones y eventos.

### 6.1. Resultados de la primera carga

| Dimensión | Registros cargados |
|---|---:|
| dim_fecha | 2.193 |
| dim_tienda | 55 |
| dim_familia | 34 |
| dim_promocion | 3 |
| dim_evento | 114 |
| **Total** | **2.399** |

La primera ejecución del procedimiento se realizó satisfactoriamente. El diseño contempla la incorporación del miembro desconocido con clave -1 y la aplicación de SCD tipo 1 para actualizar atributos dimensionales sin modificar sus claves.

Se realizarán pruebas adicionales de reejecución, integridad y revisión de las cifras de control registradas en la bitácora ETL.
## 7. Verificación de la carga de dimensiones

Se ejecutó dos veces consecutivas el procedimiento almacenado gold.load_dimensiones, con el objetivo de comprobar que la recarga no genere registros duplicados.

| Dimensión | Primera carga | Segunda carga | Diferencia |
|---|---:|---:|---:|
| Fecha | 2.193 | 2.193 | 0 |
| Tienda | 55 | 55 | 0 |
| Familia | 34 | 34 | 0 |
| Promoción | 3 | 3 | 0 |
| Evento | 114 | 114 | 0 |
| **Total** | **2.399** | **2.399** | **0** |

Se verificó la existencia de un miembro desconocido con clave -1 en cada dimensión.

La dimensión fecha comprende desde el 1 de enero de 2012 hasta el 31 de diciembre de 2017, con un total de 2.192 días de calendario, de los cuales 1.684 cuentan con registros históricos de ventas.

### 7.1. Cifras de control ETL

| Dimensión | Miembros procesados | Rechazados | Estado |
|---|---:|---:|---|
| Fecha | 2.192 | 0 | OK |
| Tienda | 54 | 0 | OK |
| Familia | 33 | 0 | OK |
| Promoción | 2 | 0 | OK |
| Evento | 113 | 0 | OK |
| **Total** | **2.394** | **0** | **OK** |

Los miembros desconocidos no se incluyen en las cifras de procesamiento de negocio de la bitácora ETL.

La primera ejecución registró una duración de 6.244 milisegundos y la segunda de 6.340 milisegundos.

Los resultados demuestran que las cantidades de registros permanecen constantes después de una segunda ejecución del procedimiento de carga dimensional.
## 04/12/2026 - Ajuste del modelo dimensional coordinado con el rol A

### Cambios acordados

- El precio del petróleo se almacenará exclusivamente en gold.fact_petroleo.
- Se elimina el atributo precio_petroleo de gold.dim_fecha.
- El hecho de petróleo tendrá granularidad diaria, con el precio cotizado y el último precio conocido.
- El hecho de eventos tendrá granularidad fecha-evento, conservando los 350 registros de origen.
- El efecto de los eventos por tienda se resolverá mediante una vista de minería.
- El rol A implementará gold.load_gold para ejecutar la carga de dimensiones y posteriormente la carga de hechos.

### Archivos modificados

- sql/03_gold/01_ddl_dimensiones.sql
- sql/03_gold/02_sp_load_dimensiones.sql
- sql/03_gold/08_verificacion_dimensiones.sql

### Resultados de las pruebas

- Reducción de 17 a 16 columnas en dim_fecha.
- Eliminación de la lógica de imputación del petróleo de la carga dimensional.
- Conservación de los 2.399 registros dimensionales.
- Estabilidad de las claves sustitutas de las cinco dimensiones.
- Ejecución satisfactoria de los tres scripts en SQL Server 2025.
- Control de ausencia de precio_petroleo: OK.

### Estado

Ajuste implementado y validado localmente. Pendiente de publicación e integración en la rama main.

## 8. Integración local y validación de vistas — 05/12/2026

Los dos PR de dimensiones y ajuste de petróleo están en main. Se integró localmente la rama de hechos del rol A en `integracion/rol-b-local`, sin publicar esa integración. `gold.load_gold` terminó con 3.086.430 filas de hechos, cero tablas con error y 40.251 ms de carga de hechos; la conciliación de ventas y transacciones con Plata fue satisfactoria. El merge oficial de A y la reconstrucción desde cero siguen pendientes.

Se implementaron seis vistas en `06_vistas_mineria.sql`. La verificación confirmó 84.207 filas fecha-tienda antes y después de incorporar eventos, sin multiplicación de ventas; 1.688 días calendario (1.684 observados) en la serie nacional y 54 tiendas en 118 días comunes. La consulta de verificación se ajustó para materializar agregaciones temporales ante una limitación de memoria de SQL Server Express.

Se implementaron C3 (ranking de tiendas por promedio diario en periodo común), C4 (ventas en filas con promoción, año 2016) y C5 (comparación de ventas en feriados aplicables). Son análisis descriptivos, no estimaciones causales.

## 9. Minería y comparación de modelos — 05/12/2026

Se preparó una serie común desde `gold.vw_mineria_forecast` mediante `mineria/preparar_serie.py`: 1.598 días de entrenamiento y 90 de prueba, sin partición aleatoria. Cuatro días 25 de diciembre sin observaciones se imputaron solo en entrenamiento con el valor del mismo día de semana anterior. Se conservó `y` original. Se realizó descomposición semanal y ADF: p=0,10944 en niveles y p=3,78e-18 en primera diferencia. Se evaluó SARIMA y se optimizó utilizando validación interna temporal. El modelo optimizado (2,1,2)(1,0,1,7) sin constante convergió y obtuvo MAPE 7,159231 %. Persiste autocorrelación residual; la mejora es exploratoria tras conocer la evaluación inicial.

Prophet no pudo ejecutar su binario Stan en Windows debido al bloqueo de integridad de código de una dependencia. No se desactivó la seguridad. Se ejecutó en Colab con Prophet 1.5.0 sobre el CSV exportado de Oro, sin subir credenciales. Se entrenó con estacionalidad semanal y anual aditiva, semilla 42, y se evaluó sobre los mismos 90 días. MAPE: 8,361785 %. Los resultados se devolvieron al repositorio local. El notebook `01_prophet.ipynb` está presente y modificado localmente.

K-means consumió `gold.vw_mineria_clustering`, con cuatro variables estandarizadas, semilla 42 y K impares 3, 5, 7 y 9. Se eligió K=7 por mayor silhouette entre soluciones con al menos dos tiendas por segmento (0,295355); K=9 tenía un segmento unitario. La comprobación GridSearchCV de dos particiones favoreció K=3, lo que limita la estabilidad atribuible a K=7. PCA se utilizó solo para visualizar. Los siete segmentos contienen 8, 3, 7, 12, 11, 7 y 6 tiendas.

## 10. Persistencia y recarga de resultados — 05/12/2026

Se ejecutó `07_resultados_mineria.sql`, se validaron los CSV sin escritura y después `guardar_resultados_oro.py --aplicar`. Corrida `rol_b_20170815_v1`. Se repitió la carga y se verificaron los mismos conteos:

| Tabla | Primera carga | Recarga | Diferencia |
|---|---:|---:|---:|
| resultado_pronosticos | 416 | 416 | 0 |
| resultado_metricas | 4 | 4 | 0 |
| resultado_segmentacion | 54 | 54 | 0 |
| resultado_evaluacion_kmeans | 4 | 4 | 0 |
| Total | 478 | 478 | 0 |

Las consultas de SQL Server confirmaron ARIMA optimizado como seleccionado y K=7 como segmentación seleccionada. Los conteos por segmento coinciden con Python. El script reemplaza los registros de la misma corrida en una transacción y mapea claves de fecha y tienda contra Oro.

Pendientes: revisión de ejecución completa de los notebooks desde kernel limpio, registro de dependencias, transferencia de resultados ignorados por Git al equipo, coordinación con C, confirmación del uso alternativo de Colab respecto al requisito de lectura de Oro, PR propio tras integrar A, reconstrucción completa desde base vacía y resolución del alcance del Anexo B. El árbol de decisión y Power BI corresponden a C; no se certifican aquí.

## 05/12/2026 — Pruebas finales de reproducibilidad

Se realizaron nuevas ejecuciones de los tres algoritmos desarrollados por el rol B, verificando la coincidencia de sus resultados con las ejecuciones originales.

- K-means: se reprodujeron los siete segmentos, las 54 tiendas y las métricas de evaluación para K = 3, 5, 7 y 9.
- Prophet: se reprodujeron las métricas MAE = 72.594,858834, RMSE = 94.498,026986 y MAPE = 8,361785 %. Se corrigió la carga del CSV en Google Colab.
- ARIMA optimizado: se reprodujeron las métricas MAE = 64.252,832418, RMSE = 87.717,793642 y MAPE = 7,159231 %.
- Se verificó la coincidencia de los resultados de las pruebas ADF y Ljung-Box.
- Se ejecutó la validación conjunta mediante guardar_resultados_oro.py, obteniendo 416 pronósticos, cuatro métricas, 54 tiendas segmentadas y cuatro evaluaciones de K-means.
- Las pruebas anteriores de persistencia y recarga confirmaron un total de 478 registros sin duplicados.

**Resultado:** reproducción numérica satisfactoria de los algoritmos del rol B en los entornos utilizados.

**Pendientes:** integración grupal, reconstrucción completa desde una base vacía y verificación de la ejecución integral del proyecto. Prophet requiere el entorno alternativo de Google Colab debido al bloqueo de integridad de código de Windows.