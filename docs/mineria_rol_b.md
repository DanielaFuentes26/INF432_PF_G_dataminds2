# Minería y guía de ejecución — Rol B

INF432 · DataMinds2 · Corporación Favorita · evidencia local del 05/12/2026.

## 1. Fuente, preparación y consultas

Oro contiene cinco dimensiones y cuatro hechos validados localmente. Los algoritmos de pronóstico consumen la exportación de `gold.vw_mineria_forecast`; K-means consume `gold.vw_mineria_clustering`. No se usan directamente archivos de Kaggle para entrenar. Se conserva el indicador de días observados y se evita utilizar valores futuros de petróleo o promociones como regresores.

| Consulta | Resultado observado | Uso propuesto |
|---|---|---|
| C3 ranking de tiendas | Tienda 44: 45.390,573 de ventas promedio diarias en periodo común | Priorizar seguimiento de demanda |
| C4 promociones por familia | GROCERY I: 98,67 % de ventas en filas con promoción en 2016 | Identificar familias para revisión comercial |
| C5 feriados | 49 de 54 tiendas con promedio mayor en feriados aplicables en periodo común | Planificar capacidad y abastecimiento |

Los resultados son descriptivos: las ventas en filas con promoción no identifican unidades vendidas con descuento ni efectos causales. El número de feriados observados es pequeño y varía por tienda.

## 2. Pronóstico de ventas nacionales

Serie calendario 2013-01-01 a 2017-08-15 (1.688 días, 1.684 observados). Entrenamiento: 1.598 días hasta 2017-05-17; prueba: 90 días hasta 2017-08-15. Los cuatro 25 de diciembre faltantes se imputan solo en entrenamiento con el mismo día de semana previo; no se sustituyen por cero. Se reserva `y` para valores observados, `y_modelo` para entrenamiento; al reentrenar se concatenan entrenamiento tratado y prueba real.

Descomposición aditiva semanal de periodo 7; ADF en niveles p=0,1094395, primera diferencia p=3,783914e-18. SARIMA optimizado (2,1,2)(1,0,1,7), sin constante y escala de 1e6. Se usó validación temporal interna de 90 días dentro de entrenamiento para seleccionar entre siete candidatos; se reentrenó en el entrenamiento completo. Prophet: crecimiento lineal, estacionalidad semanal y anual aditiva, sin estacionalidad diaria, changepoint_prior_scale=0,05, seasonality_prior_scale=10, intervalo nominal 95 %. Semilla 42. No incorpora regresores externos.

| Modelo | MAE | RMSE | MAPE (%) |
|---|---:|---:|---:|
| ARIMA inicial | 355979,062643 | 428070,555717 | 44,086287 |
| Referencia estacional | 93467,945989 | 130808,949960 | 10,063040 |
| ARIMA optimizado | 64252,832418 | 87717,793642 | 7,159231 |
| Prophet | 72594,858834 | 94498,026986 | 8,361785 |

ARIMA optimizado se seleccionó por menor RMSE y también obtuvo menor MAE y MAPE. La optimización posterior a conocer el resultado inicial es exploratoria; no equivale a una prueba independiente adicional. Ljung-Box del modelo optimizado: p=3,006767e-19 (lag 14), p=2,386658e-20 (lag 28); persiste autocorrelación residual. Los intervalos son nominales, no garantías de cobertura.

Tras evaluar, ambos modelos se reentrenaron con los 1.688 días para pronosticar 28 días (2017-08-16 a 2017-09-12). Totales pronosticados: ARIMA 23.629.785,85; Prophet 24.832.914,99. No son ingresos ni ventas reales posteriores. Uso propuesto: apoyar planificación nacional de abastecimiento; para decidir cantidades por SKU o tienda hacen falta datos de inventario, plazos y pronósticos a ese grano.

## 3. Segmentación de tiendas

54 tiendas, periodo común 2017-04-20 a 2017-08-15 (118 días). Variables estandarizadas con StandardScaler: promedio diario de ventas, coeficiente de variación, proporción de ventas en filas con promoción y ventas por transacción. K-means++ con semilla 42, n_init=30, max_iter=300. Identificadores y cluster original no intervienen en el ajuste. PCA de dos componentes (69,29 % de varianza explicada) solo se usa para visualizar.

| K | Inercia | Silhouette | Davies-Bouldin | Mínimo tiendas | Silhouette CV |
|---:|---:|---:|---:|---:|---:|
| 3 | 123,909687 | 0,247610 | 1,310623 | 8 | 0,176532 |
| 5 | 82,892215 | 0,275927 | 1,098394 | 5 | 0,173833 |
| 7 | 62,309034 | 0,295355 | 1,066378 | 3 | 0,103444 |
| 9 | 48,533144 | 0,306806 | 0,851946 | 1 | 0,125612 |

K=7 maximiza silhouette sujeto a mínimo dos tiendas por segmento. K=9 se descarta por segmento unitario. GridSearchCV con KFold de dos particiones favorece K=3; es un contraste limitado y no un resultado que confirme K=7. Dos tiendas presentan silhouette individual negativo. La separación es modesta, por lo que se propone utilizar los segmentos como apoyo descriptivo y revisar estabilidad antes de decisiones rígidas.

| Segmento | Tiendas | Promedio diario | Perfil descriptivo |
|---:|---:|---:|---|
| 1 | 8 | 7670,51 | Bajo volumen, relativamente estable |
| 2 | 3 | 7903,45 | Bajo volumen, más variable |
| 3 | 7 | 14352,13 | Volumen medio, alta proporción en filas con promoción |
| 4 | 12 | 14408,32 | Volumen medio, variabilidad moderada |
| 5 | 11 | 15392,00 | Volumen medio, variable |
| 6 | 7 | 15453,44 | Volumen medio, relativamente estable |
| 7 | 6 | 37251,71 | Alto volumen |

Uso propuesto: diferenciar frecuencia de revisión, planificación de demanda y seguimiento comercial. No fijar stock de seguridad solo con estos perfiles ni interpretar promociones causalmente.

## 4. Persistencia y consumo por Power BI

Corrida `rol_b_20170815_v1`: 416 predicciones, 4 métricas, 54 segmentos y 4 evaluaciones K. Carga y recarga verificadas en SQL Server. El script valida fechas, valores reales y métricas; resuelve claves de dimensiones y reemplaza únicamente la corrida indicada en transacción. Véase diccionario de datos.

Para Power BI: filtrar por corrida y modelo; separar fase prueba/futuro; relacionar `resultado_pronosticos.fecha_key` con dim_fecha y `resultado_segmentacion.tienda_key` con dim_tienda. No sumar `y_real` entre modelos ni sumar pronósticos alternativos. Las métricas deben compararse, no agregarse como ventas. La clasificación y el tablero corresponden al rol C. La asignación de decisiones debe ratificarse en la matriz grupal.

## 5. Guía de reproducción local (orden propuesto)

**Precondiciones:** base DW_StoreSales con dimensiones y hechos cargados por el flujo del equipo; Python 3.13, SQL Server, ODBC Driver 17 y autenticación integrada de Windows. `conexion.py` acepta `DW_SERVER`, `DW_DATABASE` y `DW_ODBC_DRIVER`. No subir credenciales. Adaptar el servidor a la instancia local. No ejecutar scripts destructivos sobre una base en uso. El flujo completo desde base vacía corresponde a la integración grupal y aún no fue verificado por B.

Desde la raíz del repositorio, con el entorno existente:

```powershell
.\.venv\Scripts\python.exe -m pip check
.\.venv\Scripts\python.exe .\mineria\conexion.py --hechos
sqlcmd -S 'lpc:.\SQLEXPRESS2025' -E -C -b -W -d DW_StoreSales -i '.\sql\03_gold\06_vistas_mineria.sql'
sqlcmd -S 'lpc:.\SQLEXPRESS2025' -E -C -b -W -d DW_StoreSales -i '.\sql\04_consultas\00_verificacion_vistas_mineria.sql'
.\.venv\Scripts\python.exe .\mineria\preparar_serie.py
```

En un entorno nuevo, instalar `mineria/requirements.txt` con pip tras crear/activar el entorno y comprobar compatibilidad. El archivo registra versiones directas del entorno local, no un lock completo ni una garantía de instalación en otro SO.

**Prophet primero:** debido al bloqueo de integridad de código de Windows, abrir `mineria/01_prophet.ipynb` en Colab, instalar Prophet 1.5.0 (versión observada allí), subir `data/processed/forecast/serie_compartida.csv` exportado desde Oro y ejecutar en orden desde un runtime nuevo. Descargar el ZIP después de generar el futuro y extraer sus cuatro archivos directamente en `data/processed/forecast/`. Se usó Python 3.13, pandas 2.2.3 y numpy 2.4.6 en Colab. No exponer el servidor ni transferir credenciales. Confirmar con el docente que acepta esta exportación intermedia de Oro frente a lectura directa desde Python en el entorno de ejecución. Si requiere lectura directa, utilizar un entorno autorizado que permita ejecutar Prophet y acceder a Oro de forma segura.

**ARIMA y K-means:** iniciar JupyterLab con el Python del entorno local; ejecutar `02_arima_y_comparacion.ipynb` y `03_kmeans.ipynb` de principio a fin desde kernel limpio. Prophet debe haberse exportado antes de la celda de comparación final de ARIMA. Si aparecen dependencias de estados previos, corregir el notebook antes de certificar reproducibilidad. Esta ejecución integral aún está pendiente; las ejecuciones parciales sí fueron verificadas.

Archivos necesarios para la carga (relativos a `data/processed/`):

- forecast/serie_compartida.csv
- forecast/arima_opt_prueba.csv
- forecast/arima_opt_futuro.csv
- forecast/prophet_prueba.csv
- forecast/prophet_futuro.csv
- forecast/comparacion_final_modelos.csv
- clustering/kmeans_segmentos.csv
- clustering/kmeans_metricas.csv
- clustering/kmeans_gridsearch.csv

La regla `data/processed/*` los excluye de Git. Regenerarlos o compartir una copia autorizada por separado al equipo, sin datos originales masivos ni credenciales. La carga verifica los archivos presentes, no certifica que se hayan generado en el mismo equipo.

```powershell
sqlcmd -S 'lpc:.\SQLEXPRESS2025' -E -C -b -W -d DW_StoreSales -i '.\sql\03_gold\07_resultados_mineria.sql'
.\.venv\Scripts\python.exe .\mineria\guardar_resultados_oro.py
.\.venv\Scripts\python.exe .\mineria\guardar_resultados_oro.py --aplicar
```

Repetir la última instrucción y consultar los conteos de las cuatro tablas filtrando la corrida; deben ser 416, 4, 54 y 4. Verificar los siete segmentos y el modelo seleccionado. Los resultados de referencia no deben cambiarse manualmente para forzar coincidencia.

## 6. Monitoreo propuesto y pendientes

Para uso operativo futuro, comparar pronósticos con nuevas observaciones cuando existan, registrar MAE/RMSE/MAPE y cobertura de intervalos; reentrenar ante degradación sostenida o cambio de patrón, usando validación cronológica. Revisar periódicamente tamaño, silhouette y estabilidad de segmentos y cambios en sus cuatro variables. La periodicidad y umbrales definitivos requieren acuerdo del equipo y validación con datos nuevos; no se han implementado alertas ni reentrenamiento automático.

Pendiente: integración oficial de hechos a main, prueba completa de reconstrucción, ejecución limpia de los notebooks, aceptación de Colab por el docente, discrepancia de cantidades del Anexo B frente a la rúbrica, entrega al rol C y verificación del tablero y clasificación. El alcance del rol B no acredita por sí solo el cumplimiento de todos los requisitos del proyecto.
