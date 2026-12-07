r"""Guarda en Oro los resultados del arbol de decision y del KPI de promocion (decision D3).

Sin --aplicar solo calcula y valida; no escribe nada.
Con --aplicar borra la corrida anterior y escribe todo en una sola transaccion.
Requiere haber ejecutado sql/03_gold/10_resultados_arbol_kpi.sql.
Ejecutar desde la raiz del repositorio:
    .\.venv\Scripts\python.exe mineria\04_guardar_arbol_kpi_oro.py
    .\.venv\Scripts\python.exe mineria\04_guardar_arbol_kpi_oro.py --aplicar
"""
import argparse
import sys
from contextlib import closing
from pathlib import Path

import pandas as pd
from sklearn.metrics import accuracy_score
from sklearn.tree import DecisionTreeClassifier

sys.path.insert(0, str(Path(__file__).resolve().parent))
from conexion import conectar

CORRIDA = "dani_arbol_d3_v1"
UMBRAL_PROMOCION = 0.5
SEMILLA = 42
MINIMO_FILAS_MES = 5
MINIMO_MESES = 6
FILAS_ESPERADAS = 1299
FAMILIAS_ESPERADAS = 33

CONSULTA_ARBOL = """
SELECT d.anio, d.mes, fa.family,
       SUM(v.sales) AS ventas,
       SUM(CASE WHEN v.onpromotion > 0 THEN v.sales ELSE 0 END) AS ventas_con_promocion
FROM gold.fact_ventas AS v
JOIN gold.dim_fecha AS d ON d.fecha_key = v.fecha_key
JOIN gold.dim_familia AS fa ON fa.familia_key = v.familia_key
WHERE v.fecha_key <> -1 AND v.tienda_key <> -1 AND v.familia_key <> -1
  AND d.fecha >= '2014-01-01' AND d.fecha <= '2017-07-31'
GROUP BY d.anio, d.mes, fa.family
"""

CONSULTA_KPI = """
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


def leer(cn, sql):
    cur = cn.cursor()
    cur.execute(sql)
    columnas = [c[0] for c in cur.description]
    return pd.DataFrame.from_records(cur.fetchall(), columns=columnas)


def _nulo(valor):
    return None if pd.isna(valor) else float(valor)


def calcular_arbol(datos):
    df = datos.copy()
    df["ventas"] = df["ventas"].astype(float)
    df["ventas_con_promocion"] = df["ventas_con_promocion"].astype(float)
    df = df[df["ventas"] > 0].reset_index(drop=True)
    df["promocion_alta"] = (df["ventas_con_promocion"] / df["ventas"] > UMBRAL_PROMOCION).astype(int)
    df["trimestre"] = (df["mes"] - 1) // 3 + 1
    X = pd.concat([df[["anio", "mes", "trimestre", "ventas"]],
                   pd.get_dummies(df["family"], prefix="familia", dtype=int)], axis=1)
    y = df["promocion_alta"]
    entrena = (df["anio"] <= 2016).to_numpy()
    prueba = (df["anio"] == 2017).to_numpy()

    modelo = DecisionTreeClassifier(max_depth=3, min_samples_leaf=20, random_state=SEMILLA)
    modelo.fit(X[entrena], y[entrena])
    predicho = modelo.predict(X)
    referencia = [int(y[entrena].mode()[0])] * int(prueba.sum())

    metricas = {
        "exactitud_arbol_prueba_2017": accuracy_score(y[prueba], predicho[prueba]),
        "exactitud_referencia_prueba_2017": accuracy_score(y[prueba], referencia),
        "filas_entrenamiento": float(entrena.sum()),
        "filas_prueba": float(prueba.sum()),
        "umbral_promocion": UMBRAL_PROMOCION,
        "profundidad_maxima": 3.0,
        "minimo_filas_hoja": 20.0,
    }
    predicciones = pd.DataFrame({
        "anio": df["anio"],
        "mes": df["mes"],
        "familia": df["family"],
        "particion": ["entrenamiento" if e else "prueba" for e in entrena],
        "real": y,
        "predicha": predicho,
    })
    return metricas, predicciones


def calcular_kpi(datos):
    df = datos.copy()
    for col in ["promedio_con_promocion", "promedio_sin_promocion"]:
        df[col] = df[col].astype(float)
    suficiente = (
        (df["filas_con_promocion"] >= MINIMO_FILAS_MES)
        & (df["filas_sin_promocion"] >= MINIMO_FILAS_MES)
        & (df["promedio_sin_promocion"] > 0)
    )
    mensual = df[suficiente].copy()
    mensual["incremento"] = 100 * (
        (mensual["promedio_con_promocion"] - mensual["promedio_sin_promocion"])
        / mensual["promedio_sin_promocion"]
    )
    resumen = (
        mensual.groupby("family")
        .agg(meses_validos=("incremento", "size"),
             incremento_mediano_pct=("incremento", "median"),
             incremento_minimo_pct=("incremento", "min"),
             incremento_maximo_pct=("incremento", "max"))
        .reset_index()
    )
    resumen["suficiente"] = resumen["meses_validos"] >= MINIMO_MESES
    return resumen


def main():
    parser = argparse.ArgumentParser(description="Guardar resultados de D3 en Oro")
    parser.add_argument("--aplicar", action="store_true", help="Escribir en Oro")
    args = parser.parse_args()

    with closing(conectar()) as cn:
        df_arbol = leer(cn, CONSULTA_ARBOL)
        df_kpi = leer(cn, CONSULTA_KPI)

    metricas, predicciones = calcular_arbol(df_arbol)
    if len(predicciones) != FILAS_ESPERADAS or predicciones["familia"].nunique() != FAMILIAS_ESPERADAS:
        raise SystemExit(f"Filas o familias distintas de lo esperado: {len(predicciones)} filas.")
    resumen = calcular_kpi(df_kpi)

    print(f"Corrida: {CORRIDA}")
    for nombre, valor in metricas.items():
        print(f"  {nombre}: {valor:.3f}")
    print(f"Filas de predicciones: {len(predicciones)} | familias con KPI: {len(resumen)}")

    if not args.aplicar:
        print("Modo prueba: no se escribio nada. Para guardar, ejecuta con --aplicar.")
        return

    filas_metricas = [(CORRIDA, nombre, float(valor)) for nombre, valor in metricas.items()]
    filas_predicciones = [
        (CORRIDA, int(r.anio), int(r.mes), r.familia, r.particion, int(r.real), int(r.predicha))
        for r in predicciones.itertuples(index=False)
    ]
    filas_kpi = [
        (CORRIDA, r.family, int(r.meses_validos), _nulo(r.incremento_mediano_pct),
         _nulo(r.incremento_minimo_pct), _nulo(r.incremento_maximo_pct), bool(r.suficiente))
        for r in resumen.itertuples(index=False)
    ]

    with closing(conectar()) as cn:
        cur = cn.cursor()
        try:
            cur.execute("DELETE FROM gold.resultado_arbol_promocion_metricas WHERE corrida = ?", CORRIDA)
            cur.execute("DELETE FROM gold.resultado_arbol_promocion_predicciones WHERE corrida = ?", CORRIDA)
            cur.execute("DELETE FROM gold.resultado_kpi_promocion WHERE corrida = ?", CORRIDA)
            cur.executemany(
                "INSERT INTO gold.resultado_arbol_promocion_metricas (corrida, metrica, valor) "
                "VALUES (?, ?, ?)",
                filas_metricas)
            cur.executemany(
                "INSERT INTO gold.resultado_arbol_promocion_predicciones "
                "(corrida, anio, mes, familia, particion, promocion_alta_real, promocion_alta_predicha) "
                "VALUES (?, ?, ?, ?, ?, ?, ?)",
                filas_predicciones)
            cur.executemany(
                "INSERT INTO gold.resultado_kpi_promocion "
                "(corrida, familia, meses_validos, incremento_mediano_pct, incremento_minimo_pct, "
                "incremento_maximo_pct, suficiente_para_interpretar) "
                "VALUES (?, ?, ?, ?, ?, ?, ?)",
                filas_kpi)
            cn.commit()
        except Exception:
            cn.rollback()
            raise

        print("\nEscritura confirmada. Conteos en Oro:")
        for tabla in ["resultado_arbol_promocion_metricas",
                      "resultado_arbol_promocion_predicciones",
                      "resultado_kpi_promocion"]:
            total = cur.execute(f"SELECT COUNT(*) FROM gold.{tabla} WHERE corrida = ?", CORRIDA).fetchone()[0]
            print(f"  gold.{tabla}: {total} filas")


if __name__ == "__main__":
    main()