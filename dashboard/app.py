import os
import json
from pathlib import Path
import pandas as pd
import streamlit as st
import plotly.express as px

st.set_page_config(page_title='EU Food Safety Early Warning', layout='wide')
ROOT = Path(__file__).resolve().parent.parent
P = ROOT / 'data/processed'
ORDER = ['Critical', 'High', 'Medium', 'Low']
COLORS = dict(zip(ORDER, ['#b91c1c','#ea580c','#ca8a04','#15803d']))

@st.cache_data(ttl=60)
def read(path):
    return pd.read_csv(path, dtype={'origin_country_iso':str,'hs2_code':str})

def table(path):
    if not path.exists():
        st.info(f'Missing {path.name}. Run the corresponding notebook first.')
        return pd.DataFrame()
    return read(path)

@st.cache_data(ttl=60)
def db_read(url, model, experiment):
    from sqlalchemy import create_engine, text
    engine = create_engine(url)
    try:
        with engine.connect() as conn:
            return pd.read_sql(text('SELECT * FROM analytical.quarterly_risk_priorities WHERE model=:m AND configuration=:e AND year_quarter IN (\'2025-Q1\',\'2025-Q2\',\'2025-Q3\',\'2025-Q4\')'),conn,params={'m':model,'e':experiment})
    finally:
        engine.dispose()

def priorities():
    path=P/'dashboard/dashboard_config.json'
    if not path.exists():
        st.warning('Run Notebook 10 to generate dashboard configuration.')
        return pd.DataFrame()
    cfg=json.loads(path.read_text())
    url=os.getenv('FOOD_SAFETY_DB_URL')
    d=pd.DataFrame()
    if url:
        try:
            d=db_read(url,cfg['model'],cfg['experiment'])
        except Exception:
            st.warning('Database unavailable; using CSV fallback.')
    if d.empty:
        d=table(P/'dashboard/quarterly_risk_priorities.csv')
        st.caption('Source: Notebook 10 CSV export')
    else:
        st.caption('Source: PostgreSQL analytical.quarterly_risk_priorities')
    if d.empty: return d
    d=d[d.model.eq(cfg['model']) & d.configuration.eq(cfg['experiment'])].copy()
    d.hs2_code=d.hs2_code.astype(str).str.zfill(2)
    if not cfg.get('publication_availability_verified',False):
        st.warning('Retrospective estimates: source publication dates have not been verified.')
    dim=ROOT/'data/dim_country.csv'
    if dim.exists():
        c=read(dim)
        if {'country_iso','country_name_en'}.issubset(c.columns):
            d=d.merge(c[['country_iso','country_name_en']].drop_duplicates('country_iso'),left_on='origin_country_iso',right_on='country_iso',how='left')
    return d

st.title('EU Food Safety Early Warning System')
st.caption('2025 retrospective backtest | Predicted notification risk, not confirmed contamination')
page=st.sidebar.radio('Dashboard',['Executive Overview','Risk Prioritisation','Geographic Risk','Model Performance','Feature Ablation','Model Explainability','Data Quality'])
if st.sidebar.button('Refresh data'):
    st.cache_data.clear()
    st.rerun()

if page in ['Executive Overview','Risk Prioritisation','Geographic Risk']:
    d=priorities()
    if d.empty: st.stop()
    quarters=sorted(d.year_quarter.unique(),reverse=True)
    q=st.sidebar.selectbox('Quarter',quarters)
    full=d[d.year_quarter.eq(q)].copy()
    countries=st.sidebar.multiselect('Origin country (ISO)',sorted(full.origin_country_iso.unique()))
    products=st.sidebar.multiselect('HS2 commodity',sorted(full.hs2_code.unique()))
    levels=st.sidebar.multiselect('Priority',ORDER,default=ORDER)
    g=full[full.priority.isin(levels)].copy()
    if countries: g=g[g.origin_country_iso.isin(countries)]
    if products: g=g[g.hs2_code.isin(products)]
    g=g.sort_values('rank')
    st.caption(f"Model: {full.model.iloc[0].upper()} / {full.configuration.iloc[0]} | Ranks remain relative to the full quarter.")
    a,b,c,e=st.columns(4)
    a.metric('Filtered records',len(g)); b.metric('Critical',int(g.priority.eq('Critical').sum())); c.metric('High',int(g.priority.eq('High').sum())); e.metric('Top 10% records',int(g.priority.isin(['Critical','High']).sum()))
    if g.empty: st.info('No records match the filters.'); st.stop()
    if page=='Executive Overview':
        counts=g.groupby('priority').size().reindex(ORDER,fill_value=0).rename('records').reset_index()
        st.plotly_chart(px.bar(counts,x='priority',y='records',color='priority',color_discrete_map=COLORS,category_orders={'priority':ORDER}),use_container_width=True)
        trend=d.groupby(['year_quarter','priority']).size().rename('records').reset_index()
        st.plotly_chart(px.bar(trend,x='year_quarter',y='records',color='priority',color_discrete_map=COLORS,category_orders={'priority':ORDER},title='All records: quarterly priorities'),use_container_width=True)
    elif page=='Geographic Risk':
        top=g[g.priority.isin(['Critical','High'])].groupby('origin_country_iso').size().rename('priority_records').reset_index()
        if top.empty: st.info('No top-10% records in current filters.')
        else:
            st.plotly_chart(px.choropleth(top,locations='origin_country_iso',locationmode='ISO-3',color='priority_records',title='Top-10% country–commodity combinations by origin'),use_container_width=True)
            st.dataframe(top.sort_values('priority_records',ascending=False),hide_index=True)
        st.caption('Counts are not country-level probabilities; ISO-3 codes without map geometry may be omitted from the map.')
    st.subheader('Monitoring priorities')
    cols=[c for c in ['rank','origin_country_iso','country_name_en','hs2_code','risk_score','priority'] if c in g]
    st.dataframe(g[cols],hide_index=True,use_container_width=True)
    st.download_button('Download filtered records',g.to_csv(index=False),'risk_priorities.csv','text/csv')
    st.caption('Priority cutoffs: top 5%, next 5%, next 10%, remaining records; rounded up at each cumulative cutoff.')
elif page=='Model Performance':
    d=table(P/'backtesting/backtest_summary.csv')
    q=table(P/'backtesting/backtest_quarterly_metrics.csv')
    cap=st.selectbox('Monitoring capacity',[.05,.10,.20],index=1,format_func=lambda x:f'{x:.0%}')
    if not d.empty:
        g=d[d.capacity.round(2).eq(cap)]
        metric=st.selectbox('Metric',['recall','precision','lift','ndcg','average_precision','brier','roc_auc'])
        st.plotly_chart(px.bar(g,x='model',y=metric,color='model'),use_container_width=True)
        st.dataframe(g,hide_index=True)
        if not q.empty: st.plotly_chart(px.line(q[q.capacity.round(2).eq(cap)],x='year_quarter',y=metric,color='model',markers=True),use_container_width=True)
    st.caption('Macro quarterly metrics. Historical baseline has no probability calibration score.')
elif page=='Feature Ablation':
    d=table(P/'ablation/ablation_summary.csv')
    if not d.empty:
        g=d[d.capacity.round(2).eq(.10)].sort_values('experiment')
        metric=st.selectbox('Metric',['recall','lift','average_precision','brier'])
        st.plotly_chart(px.line(g,x='experiment',y=metric,color='model',markers=True,hover_data=['sources']),use_container_width=True)
        st.dataframe(g,hide_index=True)
    delta=table(P/'ablation/incremental_contribution.csv')
    if not delta.empty: st.dataframe(delta,hide_index=True)
    st.caption('2024 validation; incremental contribution depends on source addition order.')
elif page=='Model Explainability':
    folder=P/'explainability'
    d=table(folder/'xgboost_feature_importance.csv')
    if not d.empty: st.plotly_chart(px.bar(d.nlargest(15,'mean_abs_shap').sort_values('mean_abs_shap'),x='mean_abs_shap',y='feature',orientation='h'),use_container_width=True)
    for name in ['source_importance.png','shap_summary.png','shap_high_risk.png','shap_typical_risk.png']:
        if (folder/name).exists(): st.image(str(folder/name))
    for name in ['hgam_summary.txt','hgam_warnings.txt']:
        if (folder/name).exists():
            with st.expander(name): st.code((folder/name).read_text())
    pdf=folder/'hgam_smooth_effects.pdf'
    if pdf.exists(): st.download_button('HGAM smooth effects (PDF)',pdf.read_bytes(),pdf.name,'application/pdf')
    st.caption('SHAP explains model log-odds, not causal effects.')
else:
    st.subheader('Data quality and preprocessing')
    for path in sorted(P.glob('*.csv'))+sorted((P/'modelling').glob('*report.csv'))+sorted((P/'modelling').glob('*coverage.csv')):
        if any(s in path.stem.lower() for s in ['quality','missing','validation','coverage','report','split']):
            with st.expander(path.stem): st.dataframe(read(path),hide_index=True)
    manifest=P/'modelling/feature_manifest.json'
    if manifest.exists():
        m=json.loads(manifest.read_text()); st.write('Source publication availability verified:',m.get('publication_availability_verified',False)); st.json(m,expanded=False)
    else: st.info('Run Notebooks 01–03 first.')
