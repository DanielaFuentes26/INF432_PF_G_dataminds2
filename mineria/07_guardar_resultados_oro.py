"""Carga transaccional de resultados Rol B; usar --aplicar solo tras validar.
No carga datos fuente ni modifica los hechos o el trabajo del Rol C.
"""
import argparse
from pathlib import Path
from contextlib import closing
import numpy as np
import pandas as pd
from conexion import conectar

ROOT = Path(__file__).resolve().parents[1]
F = ROOT / 'data' / 'processed' / 'forecast'
C = ROOT / 'data' / 'processed' / 'clustering'
RUN = 'rol_b_20170815_v1'
MODELOS = ['ARIMA inicial', 'ARIMA optimizado', 'Referencia estacional', 'Prophet']

def check(ok, message):
    if not ok:
        raise ValueError(message)

def read(path, cols):
    df = pd.read_csv(path)
    check(set(cols).issubset(df.columns), f'Columnas faltantes: {path.name}: {set(cols)-set(df.columns)}')
    return df

def fechas(df, start, end):
    df = df.copy()
    df['ds'] = pd.to_datetime(df['ds'], errors='raise')
    df = df.sort_values('ds').reset_index(drop=True)
    check(np.array_equal(df.ds.to_numpy(), pd.date_range(start,end).to_numpy()), 'Fechas incorrectas o duplicadas')
    return df

def numeric(df, cols):
    for col in cols:
        df[col] = pd.to_numeric(df[col], errors='raise')
    check(np.isfinite(df[cols].to_numpy(dtype=float)).all(), f'Valores invalidos: {cols}')

def metrics(y,p):
    e=y-p; nz=y!=0
    check(nz.any(),'MAPE indefinido')
    return float(np.mean(np.abs(e))), float(np.sqrt(np.mean(e**2))), float(100*np.mean(np.abs(e[nz]/y[nz])))

def preparar():
    acols=['ds','y','arima','arima_inferior','arima_superior','arima_optimizado','arima_opt_inferior','arima_opt_superior','referencia']
    pcols=['ds','y','yhat','yhat_lower','yhat_upper']
    a=fechas(read(F/'arima_opt_prueba.csv',acols),'2017-05-18','2017-08-15')
    p=fechas(read(F/'prophet_prueba.csv',pcols),'2017-05-18','2017-08-15')
    numeric(a,acols[1:]); numeric(p,pcols[1:])
    s=read(F/'serie_compartida.csv',['ds','y','particion']); s=s[s.particion=='prueba']
    s=fechas(s,'2017-05-18','2017-08-15'); numeric(s,['y'])
    check(np.allclose(a.y,p.y,rtol=0,atol=1e-6) and np.allclose(a.y,s.y,rtol=0,atol=1e-6),'Valores reales diferentes')
    pron=[]; mets=[]
    def append(df, model, fase, pred, lo=None, hi=None):
        cols=[pred]+([lo,hi] if lo else [])
        numeric(df,cols)
        if lo:
            check(((df[lo]<=df[pred])&(df[pred]<=df[hi])).all(),f'Intervalos invalidos: {model}')
        for _,r in df.iterrows():
            pron.append((model,fase,r.ds.date(),float(r.y) if fase=='prueba' else None,float(r[pred]),float(r[lo]) if lo else None,float(r[hi]) if hi else None))
    for model,df,pred,lo,hi in [(MODELOS[0],a,'arima','arima_inferior','arima_superior'),(MODELOS[1],a,'arima_optimizado','arima_opt_inferior','arima_opt_superior'),(MODELOS[2],a,'referencia',None,None),(MODELOS[3],p,'yhat','yhat_lower','yhat_upper')]:
        append(df,model,'prueba',pred,lo,hi)
        mets.append((model,*metrics(df.y.to_numpy(float),df[pred].to_numpy(float))))
    for model,fn in [(MODELOS[1],'arima_opt_futuro.csv'),(MODELOS[3],'prophet_futuro.csv')]:
        fut=fechas(read(F/fn,['ds','yhat','yhat_lower','yhat_upper']),'2017-08-16','2017-09-12')
        append(fut,model,'futuro','yhat','yhat_lower','yhat_upper')
    reported=read(F/'comparacion_final_modelos.csv',['modelo','MAE','RMSE','MAPE_pct','n_prueba']).set_index('modelo')
    check(reported.index.is_unique and set(reported.index)==set(MODELOS),'Modelos de comparacion incorrectos')
    for name,mae,rmse,mape in mets:
        r=reported.loc[name]
        check(int(r.n_prueba)==90 and np.allclose([mae,rmse,mape],r[['MAE','RMSE','MAPE_pct']].to_numpy(float),rtol=1e-8,atol=1e-6),f'Metricas no coinciden: {name}')
    best=min(mets,key=lambda x:x[2])[0]
    scols=['store_nbr','segmento','k_elegido','ventas_promedio_diario','coef_variacion_ventas','proporcion_ventas_filas_con_promocion','ventas_por_transaccion','silhouette_individual']
    seg=read(C/'kmeans_segmentos.csv',scols+['periodo_desde','periodo_hasta']); numeric(seg,scols)
    check(len(seg)==54 and seg.store_nbr.is_unique and set(seg.store_nbr)==set(range(1,55)),'Cobertura de tiendas incorrecta')
    check(seg.k_elegido.nunique()==1,'K inconsistente'); k=int(seg.k_elegido.iloc[0]); check(k in [3,5,7,9] and set(seg.segmento)==set(range(1,k+1)), 'Segmentos invalidos')
    check(seg.groupby('segmento').size().min()>=2,'Segmento unitario: revisar')
    check(pd.to_datetime(seg.periodo_desde).eq(pd.Timestamp('2017-04-20')).all() and pd.to_datetime(seg.periodo_hasta).eq(pd.Timestamp('2017-08-15')).all(),'Periodo de segmentacion incorrecto')
    kcols=['k','inercia','silhouette','davies_bouldin','min_tiendas','max_tiendas']
    km=read(C/'kmeans_metricas.csv',kcols); numeric(km,kcols)
    cv=read(C/'kmeans_gridsearch.csv',['k','silhouette_media_cv']); check(cv.k.is_unique,'K duplicado CV')
    km=km.merge(cv[['k','silhouette_media_cv']],on='k',validate='one_to_one')
    check(len(km)==4 and set(km.k)=={3,5,7,9},'Candidatos K incorrectos')
    elig=km[km.min_tiendas>=2].sort_values(['silhouette','k'],ascending=[False,True]); check(not elig.empty and int(elig.iloc[0].k)==k,'Regla de seleccion K no coincide')
    check(len(pron)==416,'Cantidad de pronosticos incorrecta')
    return pron,mets,best,seg,k,km

def main(apply):
    pron,mets,best,seg,k,km=preparar()
    print('CSV verificados:',len(pron),'pronosticos;',len(mets),'metricas;',len(seg),'tiendas;',len(km),'candidatos K')
    print('Modelo seleccionado:',best,'| K seleccionado:',k)
    with closing(conectar()) as cn:
        cur=cn.cursor(); print('Servidor / BD:',tuple(cur.execute('SELECT @@SERVERNAME, DB_NAME()').fetchone()))
        datekeys={r[1]:int(r[0]) for r in cur.execute("SELECT fecha_key,fecha FROM gold.dim_fecha WHERE fecha BETWEEN '2017-05-18' AND '2017-09-12'")}
        storekeys={int(r[1]):int(r[0]) for r in cur.execute('SELECT tienda_key,store_nbr FROM gold.dim_tienda WHERE tienda_key<>-1')}
        check(all(d in datekeys for _,_,d,*_ in pron),'Fechas no encontradas en Oro')
        check(set(storekeys)==set(seg.store_nbr),'Tiendas de Oro no coinciden')
        tables=['resultado_pronosticos','resultado_metricas','resultado_segmentacion','resultado_evaluacion_kmeans']
        for t in tables:
            check(cur.execute('SELECT OBJECT_ID(?,N\'U\')',f'gold.{t}').fetchone()[0] is not None,f'Falta gold.{t}; ejecutar 07 primero')
        if not apply:
            print('VALIDACION OK - sin escritura. Usar --aplicar para cargar.'); return
        from datetime import date
        try:
            cur.execute('SET XACT_ABORT ON')
            for t in tables: cur.execute(f'DELETE FROM gold.{t} WHERE corrida=?',RUN)
            cur.executemany('INSERT gold.resultado_pronosticos(corrida,modelo,fase,fecha_key,y_real,yhat,yhat_lower,yhat_upper) VALUES(?,?,?,?,?,?,?,?)',[(RUN,m,f,datekeys[d],y,p,l,u) for m,f,d,y,p,l,u in pron])
            cur.executemany('INSERT gold.resultado_metricas(corrida,modelo,desde,hasta,n_prueba,mae,rmse,mape_pct,seleccionado) VALUES(?,?,?,?,?,?,?,?,?)',[(RUN,m,date(2017,5,18),date(2017,8,15),90,a,r,p,int(m==best)) for m,a,r,p in mets])
            cur.executemany('INSERT gold.resultado_segmentacion(corrida,tienda_key,segmento,k_elegido,desde,hasta,ventas_promedio_diario,coef_variacion_ventas,proporcion_ventas_filas_con_promocion,ventas_por_transaccion,silhouette_individual) VALUES(?,?,?,?,?,?,?,?,?,?,?)',[(RUN,storekeys[int(r.store_nbr)],int(r.segmento),k,date(2017,4,20),date(2017,8,15),float(r.ventas_promedio_diario),float(r.coef_variacion_ventas),float(r.proporcion_ventas_filas_con_promocion),float(r.ventas_por_transaccion),float(r.silhouette_individual)) for r in seg.itertuples()])
            cur.executemany('INSERT gold.resultado_evaluacion_kmeans(corrida,k,inercia,silhouette,davies_bouldin,min_tiendas,max_tiendas,silhouette_media_cv,seleccionado) VALUES(?,?,?,?,?,?,?,?,?)',[(RUN,int(r.k),float(r.inercia),float(r.silhouette),float(r.davies_bouldin),int(r.min_tiendas),int(r.max_tiendas),None if pd.isna(r.silhouette_media_cv) else float(r.silhouette_media_cv),int(r.k==k)) for r in km.itertuples()])
            for t,n in zip(tables,[416,4,54,4]):
                actual=cur.execute(f'SELECT COUNT(*) FROM gold.{t} WHERE corrida=?',RUN).fetchone()[0]
                check(actual==n,f'Conteo incorrecto {t}: {actual}'); print(t,actual,'OK')
            cn.commit()
        except BaseException:
            cn.rollback(); raise
    print('RESULTADOS ROL B GUARDADOS EN ORO')

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__); parser.add_argument('--aplicar',action='store_true'); main(parser.parse_args().aplicar)
