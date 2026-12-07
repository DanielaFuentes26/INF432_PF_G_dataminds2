"""Conexion reutilizable local para INF432. Autenticacion integrada de Windows.

Variables opcionales: DW_SERVER, DW_DATABASE, DW_ODBC_DRIVER.
Ejecutar: python mineria/conexion.py (prueba de solo lectura de Oro).
"""
import argparse
import os
from contextlib import closing

import pyodbc


def cadena_conexion() -> str:
    driver = os.getenv("DW_ODBC_DRIVER", "ODBC Driver 18 for SQL Server")
    server = os.getenv("DW_SERVER", r"localhost\SQLEXPRESS2025")
    database = os.getenv("DW_DATABASE", "DW_StoreSales")
    if driver not in pyodbc.drivers():
        raise RuntimeError(f"Controlador no disponible: {driver}. Instalados: {pyodbc.drivers()}")
    # TrustServerCertificate se usa exclusivamente en el entorno local.
    return (
        f"DRIVER={{{driver}}};SERVER={server};DATABASE={database};"
        "Trusted_Connection=yes;TrustServerCertificate=yes;"
    )


def conectar():
    """Devuelve una conexion pyodbc. El llamador debe cerrarla."""
    return pyodbc.connect(cadena_conexion(), timeout=10)


def crear_motor():
    """Motor SQLAlchemy para consultas con pandas; cerrar con dispose()."""
    from sqlalchemy import create_engine
    from sqlalchemy.engine import URL

    return create_engine(URL.create("mssql+pyodbc", query={"odbc_connect": cadena_conexion()}))


def verificar(incluir_hechos=False):
    tablas = {
        "dim_fecha": 2193,
        "dim_tienda": 55,
        "dim_familia": 34,
        "dim_promocion": 3,
        "dim_evento": 114,
    }
    if incluir_hechos:
        tablas.update({"fact_ventas": 3000888, "fact_transacciones": 83488,
                       "fact_petroleo": 1704, "fact_eventos": 350})
    correcto = True
    with closing(conectar()) as cn:
        cur = cn.cursor()
        print("Servidor / BD:", tuple(cur.execute("SELECT @@SERVERNAME, DB_NAME()").fetchone()))
        for tabla, esperado in tablas.items():
            # Nombres fijos del diccionario local; no se usa entrada externa.
            existe_tabla = cur.execute("SELECT OBJECT_ID(?, N'U')", f"gold.{tabla}").fetchone()[0]
            if existe_tabla is None:
                print(f"{tabla}: NO EXISTE (pendiente de integracion)")
                correcto = False
                continue
            total = cur.execute(f"SELECT COUNT_BIG(*) FROM gold.{tabla}").fetchone()[0]
            ok = total == esperado
            correcto = correcto and ok
            print(f"{tabla}: {total} | esperado={esperado} | {'OK' if ok else 'REVISAR'}")
        existe = cur.execute("SELECT COL_LENGTH(N'gold.dim_fecha', N'precio_petroleo')").fetchone()[0]
        print(f"dim_fecha sin precio_petroleo: {'OK' if existe is None else 'REVISAR'}")
        correcto = correcto and existe is None
    if not correcto:
        raise SystemExit("Las cifras no coinciden con la carga de referencia del 04-05/12/2026.")
    print("Conexion y conteos de Oro: OK")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Verificar conteos de referencia de Oro")
    parser.add_argument("--hechos", action="store_true", help="Incluir los cuatro hechos del rol A")
    verificar(parser.parse_args().hechos)
