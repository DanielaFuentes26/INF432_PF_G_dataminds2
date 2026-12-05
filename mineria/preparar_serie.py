"""Serie diaria compartida por Prophet y ARIMA. Ejecutar desde el repositorio.
No modifica Oro. Los CSV locales se excluyen de Git por .gitignore.
"""
from pathlib import Path
import pandas as pd
import numpy as np

RAIZ = Path(__file__).resolve().parents[1]
SALIDA = RAIZ / 'data' / 'processed' / 'forecast'
N_PRUEBA = 90
HORIZONTE = 28
SEMILLA = 42


def preparar(df):
    df = df[['ds', 'y', 'observado', 'es_feriado_nacional']].copy()
    df['ds'] = pd.to_datetime(df['ds']).dt.normalize()
    df = df.sort_values('ds').reset_index(drop=True)
    df['y'] = pd.to_numeric(df['y'], errors='raise')
    df['observado'] = df['observado'].astype(int)
    df['es_feriado_nacional'] = df['es_feriado_nacional'].astype(int)
    assert len(df) > N_PRUEBA + 14 and df['ds'].is_unique
    assert df['ds'].equals(pd.Series(pd.date_range(df.ds.min(), df.ds.max(), freq='D')))
    assert df['observado'].isin([0, 1]).all()
    assert df['y'].notna().eq(df['observado'].eq(1)).all()
    assert np.isfinite(df.loc[df.observado.eq(1), 'y']).all()
    df['particion'] = 'entrenamiento'
    df.loc[df.index[-N_PRUEBA:], 'particion'] = 'prueba'
    df['y_modelo'] = df['y'].where(df.particion.eq('entrenamiento'))
    df['imputado'] = 0
    # Solo entrenamiento: mismo dia de semana previo; fallback a ultimo dato pasado.
    for i in df.index[df.particion.eq('entrenamiento') & df.y.isna()]:
        prev = df.loc[:i-1, 'y_modelo'].dropna() if i else pd.Series(dtype=float)
        valor = df.at[i-7, 'y_modelo'] if i >= 7 else np.nan
        if pd.isna(valor):
            if prev.empty:
                raise ValueError('No existe observacion anterior para imputar el primer dia.')
            valor = prev.iloc[-1]
        df.at[i, 'y_modelo'] = valor
        df.at[i, 'imputado'] = 1
    assert df.loc[df.particion.eq('entrenamiento'), 'y_modelo'].notna().all()
    assert df.loc[df.particion.eq('prueba'), 'y_modelo'].isna().all()
    return df


def main():
    from conexion import crear_motor
    engine = crear_motor()
    try:
        df = pd.read_sql_query('SELECT ds, y, observado, es_feriado_nacional FROM gold.vw_mineria_forecast ORDER BY ds', engine)
    finally:
        engine.dispose()
    df = preparar(df)
    SALIDA.mkdir(parents=True, exist_ok=True)
    ruta = SALIDA / 'serie_compartida.csv'
    df.to_csv(ruta, index=False, date_format='%Y-%m-%d', float_format='%.9f')
    print('Serie:', len(df), 'dias; observados:', int(df.observado.sum()))
    for nombre, g in df.groupby('particion', sort=False):
        print(nombre, g.ds.min().date(), g.ds.max().date(), 'dias:', len(g), 'imputados:', int(g.imputado.sum()))
    print(df.loc[df.imputado.eq(1), ['ds','y_modelo']].to_string(index=False))
    print('Archivo:', ruta)

if __name__ == '__main__':
    main()
