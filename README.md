\# INF432 · Proyecto final · Grupo dataminds2



Sistema de soporte a la decisión para las ventas de Corporación Favorita. Incluye un almacén de datos por capas (bronce, plata, oro), pronósticos, minería de datos y un reporte en Power BI.



\## Decisiones que apoya



\- \*\*D1:\*\* cuánto reponer por semana, a partir del pronóstico de ventas (error MAPE).

\- \*\*D2:\*\* surtido y promociones por grupo de tiendas.

\- \*\*D3:\*\* en qué familias de productos invertir en promoción (árbol de decisión y KPI de promoción).



\## Estructura del repositorio



\- `data/raw/`: CSV originales de Kaggle. No se suben al repositorio.

\- `data/processed/`: salidas intermedias. No se suben al repositorio.

\- `sql/`: scripts de SQL Server para las capas bronce, plata y oro, y las consultas analíticas.

\- `mineria/`: pronósticos, clustering, árbol de decisión y KPI de promoción.

\- `powerbi/`: reporte de Power BI (.pbix) y su exportación en PDF.

\- `docs/`: informe técnico, bitácora ETL y diapositivas.



\## Requisitos



\- SQL Server 2025 Express, instancia `localhost\\SQLEXPRESS2025`, base de datos `DW\_StoreSales`, con autenticación de Windows.

\- Python 3 con ODBC Driver para SQL Server.

\- Power BI Desktop.



\## Cómo reproducir el proyecto



1\. Crear el entorno virtual e instalar las dependencias, desde la raíz del repositorio en PowerShell:



&#x20;  ```powershell

&#x20;  python -m venv .venv

&#x20;  .\\.venv\\Scripts\\python.exe -m pip install -r mineria\\requirements.txt

&#x20;  ```



2\. Colocar los CSV de Kaggle en `data\\raw\\`. Licencia del dataset: \[verificar en Kaggle].

3\. Crear las capas de la base de datos ejecutando `sql\\ejecutar\_todo.sql` en SSMS o con sqlcmd.

4\. Ejecutar la minería en este orden:

&#x20;  - `01\_prophet.ipynb`

&#x20;  - `02\_arima\_y\_comparacion.ipynb`

&#x20;  - `03\_kmeans.ipynb`

&#x20;  - `04\_arbol\_decision.py`: `.\\.venv\\Scripts\\python.exe mineria\\04\_arbol\_decision.py`

&#x20;  - `05\_kpi\_promocion\_mensual.py`

&#x20;  - `06\_guardar\_arbol\_kpi\_oro.py`: primero sin `--aplicar` para validar, y luego con `--aplicar` para guardar en la capa oro.

&#x20;  - `07\_guardar\_resultados\_oro.py`: igual que el anterior, primero validar y luego `--aplicar`.



&#x20;  Archivos auxiliares, sin número: `conexion.py` (conexión a SQL Server, lo importan los demás scripts) y `preparar\_serie.py` (serie de datos para pronósticos; ejecutarlo antes de `01` y `02`, porque el notebook 02 lo importa).



5\. Consultas analíticas: `sql\\04\_consultas\\` (C1 a C5).

6\. Reporte de Power BI: abrir `powerbi\\INF432\_PF\_Gdataminds2\_Informes.pbix`. Si hay que reconectar, usar `localhost\\SQLEXPRESS2025`, base `DW\_StoreSales`, modo Import.



\## Documentos de entrega



\- `docs/INF432\_PF\_Gdataminds2\_Informe.docx`

\- `docs/INF432\_PF\_Gdataminds2\_Bitacora\_ETL.pdf`

\- `docs/INF432\_PF\_Gdataminds2\_Diapositivas.pptx`

\- `powerbi/INF432\_PF\_Gdataminds2\_Informes.pdf`



\## Integrantes



\- Anthony Garnica Melgar (registro: \[completar])

\- Noelia Chonaca Quispe (registro: \[completar])

\- Daniela Alejandra Fuentes (rol C)

