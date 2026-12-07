# INF432 · Proyecto final · Grupo dataminds2

Sistema de soporte a la decisión para las ventas de Corporación Favorita. Incluye un almacén de datos por capas (bronce, plata y oro), pronósticos, minería de datos y un reporte en Power BI.

**Rubro:** retail (venta de productos en tiendas).

**Fuente de datos:** Store Sales - Time Series Forecasting, de Kaggle: https://www.kaggle.com/competitions/store-sales-time-series-forecasting

## Integrantes

- Anthony Garnica Melgar 
- Noelia Chonaca Quispe 
- Daniela Alejandra Fuentes 

## Decisiones que apoya

- **D1:** cuánto reponer por semana, a partir del pronóstico de ventas (error MAPE).
- **D2:** surtido y promociones por grupo de tiendas.
- **D3:** en qué familias de productos invertir en promoción (árbol de decisión y KPI de promoción).

## Estructura del repositorio

- `data/raw/`: CSV originales de Kaggle. No se suben al repositorio.
- `data/processed/`: salidas intermedias. No se suben al repositorio.
- `sql/`: scripts de SQL Server para las capas bronce, plata y oro, y las consultas analíticas.
- `mineria/`: pronósticos, clustering, árbol de decisión y KPI de promoción.
- `powerbi/`: reporte de Power BI (.pbix) y su exportación en PDF.
- `docs/`: informe técnico, bitácora ETL y diapositivas.

## Requisitos

- SQL Server 2025 Express, instancia `localhost\SQLEXPRESS2025`, base de datos `DW_StoreSales`, con autenticación de Windows.
- Python 3 con ODBC Driver 17 o 18 for SQL Server.
- Power BI Desktop.

## Cómo reproducir el proyecto

1. Crear el entorno virtual e instalar las dependencias, desde la raíz del repositorio en PowerShell:

   ```powershell
   python -m venv .venv
   .\.venv\Scripts\python.exe -m pip install -r mineria\requirements.txt
   ```

2. Colocar los CSV de Kaggle en `data\raw\`. Revisar la licencia del dataset en la página de Kaggle.
3. Crear las capas de la base de datos ejecutando `sql\ejecutar_todo.sql` en SSMS o con sqlcmd.
4. Ejecutar la minería en este orden:
   - `01_prophet.ipynb`
   - `02_arima_y_comparacion.ipynb`
   - `03_kmeans.ipynb`
   - `04_arbol_decision.py`: `.\.venv\Scripts\python.exe mineria\04_arbol_decision.py`
   - `05_kpi_promocion_mensual.py`
   - `06_guardar_arbol_kpi_oro.py`: primero sin `--aplicar` para validar, y luego con `--aplicar` para guardar en la capa oro.
   - `07_guardar_resultados_oro.py`: igual que el anterior, primero validar y luego `--aplicar`.

   Archivos auxiliares, sin número: `conexion.py` (conexión a SQL Server, lo importan los demás scripts) y `preparar_serie.py` (serie de datos para pronósticos; ejecutarlo antes de `01` y `02`, porque el notebook 02 lo importa).

5. Consultas analíticas: `sql\04_consultas\` (C1 a C5).
6. Reporte de Power BI: abrir `powerbi\INF432_PF_Gdataminds2_Informes.pbix`. Si hay que reconectar, usar `localhost\SQLEXPRESS2025`, base `DW_StoreSales`, modo Import.

## Documentos de entrega

- `docs/INF432_PF_Gdataminds2_Informe.docx`
- `docs/INF432_PF_Gdataminds2_Bitacora_ETL.pdf`
- `docs/INF432_PF_Gdataminds2_Diapositivas.pptx`
- `powerbi/INF432_PF_Gdataminds2_Informes.pdf`
