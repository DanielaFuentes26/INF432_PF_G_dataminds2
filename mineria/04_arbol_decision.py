"""Arbol de decision del Rol C (decision D3: en que familias conviene invertir en promocion).

Unidad de analisis: familia y mes, desde 2014 (en 2013 no hay promociones registradas).
Variable objetivo: promocion_alta = 1 si mas del 50 % de las ventas de la familia
en ese mes ocurrieron en filas con productos en promocion.
Particion temporal: entrenamiento 2014-2016, prueba 2017 (enero a julio).
Ejecutar desde la raiz del repositorio:
    .\.venv\Scripts\python.exe mineria\04_arbol_decision.py
"""
import sys
from contextlib import closing
from pathlib import Path

import numpy as np
import pandas as pd
from sklearn.metrics import accuracy_score, confusion_matrix
from sklearn.tree import DecisionTreeClassifier, export_text

sys.path.insert(0, str(Path(__file__).resolve().parent))
from conexion import conectar

SEMILLA = 42
UMBRAL_PROMOCION = 0.5

CONSULTA = """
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


def cargar_datos():
    with closing(conectar()) as cn:
        cur = cn.cursor()
        cur.execute(CONSULTA)
        columnas = [c[0] for c in cur.description]
        df = pd.DataFrame.from_records(cur.fetchall(), columns=columnas)
    df["ventas"] = df["ventas"].astype(float)
    df["ventas_con_promocion"] = df["ventas_con_promocion"].astype(float)
    df = df[df["ventas"] > 0].copy()
    df["proporcion_promocion"] = df["ventas_con_promocion"] / df["ventas"]
    df["promocion_alta"] = (df["proporcion_promocion"] > UMBRAL_PROMOCION).astype(int)
    df["trimestre"] = (df["mes"] - 1) // 3 + 1
    return df


def preparar_X(df):
    familias = pd.get_dummies(df["family"], prefix="familia", dtype=int)
    return pd.concat([df[["anio", "mes", "trimestre", "ventas"]], familias], axis=1)


def main():
    df = cargar_datos()
    print(f"Filas familia-mes: {len(df)} | familias: {df['family'].nunique()}")

    X = preparar_X(df)
    y = df["promocion_alta"]
    entrena = df["anio"] <= 2016
    prueba = df["anio"] == 2017

    print("Entrenamiento 2014-2016 (0 = baja, 1 = alta):", y[entrena].value_counts().to_dict())
    print("Prueba 2017 (0 = baja, 1 = alta):", y[prueba].value_counts().to_dict())

    arbol = DecisionTreeClassifier(max_depth=3, min_samples_leaf=20, random_state=SEMILLA)
    arbol.fit(X[entrena], y[entrena])
    pred = arbol.predict(X[prueba])
    mayoria = int(y[entrena].mode()[0])
    referencia = np.full(prueba.sum(), mayoria)

    print(f"\nExactitud del arbol en 2017: {accuracy_score(y[prueba], pred):.3f}")
    print(f"Exactitud de referencia (siempre {mayoria}): {accuracy_score(y[prueba], referencia):.3f}")
    print("Matriz de confusion (filas = real, columnas = predicho, orden 0 y 1):")
    print(confusion_matrix(y[prueba], pred, labels=[0, 1]))

    print("\nReglas del arbol:")
    print(export_text(arbol, feature_names=list(X.columns)))

    print("Variables mas importantes:")
    importancia = pd.Series(arbol.feature_importances_, index=X.columns)
    print(importancia[importancia > 0].sort_values(ascending=False).round(3))

    print("\nFamilias ordenadas por proporcion promedio de ventas con promocion:")
    resumen = (
        df.groupby("family")
        .agg(meses=("anio", "size"),
             proporcion_promocion=("proporcion_promocion", "mean"),
             ventas_promedio_mes=("ventas", "mean"))
        .sort_values("proporcion_promocion", ascending=False)
    )
    print(resumen.round(3).to_string())


if __name__ == "__main__":
    main()