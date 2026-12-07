r"""KPI de la decision D3, version mensual: incremento de ventas con promocion por familia.

Para cada familia y mes (2014-01 a 2017-07) se compara el promedio por fila fecha-tienda
con promocion frente al promedio sin promocion del mismo mes:
    incremento_mes = (promedio con promocion - promedio sin promocion) / promedio sin promocion
Luego se toma la mediana de los incrementos mensuales de cada familia.
Unidad: unidades o kg (no es dinero). Es descriptivo: no prueba causalidad.
Ejecutar desde la raiz del repositorio:
    .\.venv\Scripts\python.exe mineria\04_kpi_promocion_mensual.py
"""
import sys
from contextlib import closing
from pathlib import Path

import pandas as pd

sys.path.insert(0, str(Path(__file__).resolve().parent))
from conexion import conectar

MINIMO_FILAS_MES = 5
MINIMO_MESES = 6

CONSULTA = """
SELECT d.anio, d.mes, fa.family,
       AVG(CASE WHEN v.onpromotion > 0 THEN CONVERT(FLOAT, v.sales) END) AS promedio_con_promocion,
       AVG(CASE WHEN v.onpromotion = 0 THEN CONVERT(FLOAT, v.sales) END) AS promedio_sin_promocion,
       SUM(CASE WHEN v.onpromotion > 0 THEN 1 ELSE 0 END) AS filas_con_promocion,
       SUM(CASE WHEN v.onpromotion = 0 THEN 1 ELSE 0 END) AS filas_sin_promocion
FROM gold.fact_ventas AS v
JOIN gold.dim_fecha AS d ON d.fecha_key = v.fecha_key
JOIN gold.dim_familia AS fa ON fa.familia_key = v.familia_key
WHERE v.fecha_key <> -1 AND v.tienda_key <> -1 AND v.familia_key <> -1
  AND d.fecha >= '2014-01-01' AND d.fecha <= '2017-07-31'
GROUP BY d.anio, d.mes, fa.family
"""


def main():
    with closing(conectar()) as cn:
        cur = cn.cursor()
        cur.execute(CONSULTA)
        columnas = [c[0] for c in cur.description]
        df = pd.DataFrame.from_records(cur.fetchall(), columns=columnas)

    for col in ["promedio_con_promocion", "promedio_sin_promocion"]:
        df[col] = df[col].astype(float)

    suficiente = (
        (df["filas_con_promocion"] >= MINIMO_FILAS_MES)
        & (df["filas_sin_promocion"] >= MINIMO_FILAS_MES)
        & (df["promedio_sin_promocion"] > 0)
    )
    mensual = df[suficiente].copy()
    mensual["incremento_mes_pct"] = 100 * (
        (mensual["promedio_con_promocion"] - mensual["promedio_sin_promocion"])
        / mensual["promedio_sin_promocion"]
    )
    print(f"Familia-mes con datos suficientes: {len(mensual)} de {len(df)}")

    resumen = (
        mensual.groupby("family")
        .agg(meses_validos=("incremento_mes_pct", "size"),
             incremento_mediano_pct=("incremento_mes_pct", "median"),
             incremento_minimo_pct=("incremento_mes_pct", "min"),
             incremento_maximo_pct=("incremento_mes_pct", "max"))
        .sort_values("incremento_mediano_pct", ascending=False)
    )
    confiable = resumen["meses_validos"] >= MINIMO_MESES
    print(f"Familias con al menos {MINIMO_MESES} meses validos: {int(confiable.sum())} de {len(resumen)}")
    print(resumen.round(1).to_string())
    print("\nFamilias con pocos meses validos (no interpretar):", resumen.index[~confiable].tolist())


if __name__ == "__main__":
    main()