Risk Ranking of EU Food-Safety Alerts Using Trade Patterns and Historical Risk Indicators
Quarterly pesticide-alert risk ranking for non-EU plant-import routes (HS Chapters 06-14, 2020-2025) combining RASFF alerts, Eurostat Comext trade flows, EFSA official pesticide monitoring/border controls, and FAOSTAT national pesticide use.
1.	Prerequisites & Environment Setup
•	Python: 3.11+
•	Databases: PostgreSQL 15+ and MongoDB 7+
•	R (optional, only if refitting HGAM from scratch): R 4.3+ with mgcv

a.	Install Python dependencies from the project root:
bash
python -m pip install -r requirements.txt

b.	Create a .env file in the project root:
MONGO_URI=mongodb://localhost:27017
MONGO_DB=food_safety_ai
MONGO_COLLECTION=raw_rasff
PG_HOST=localhost
PG_PORT=5432
PG_NAME=food_safety_ai
PG_USER=food_safety_user
PG_PASSWORD=your_password
DB_HOST=localhost
DBPORT=5432
DB_NAME=food_safety_ai
DB_USER=food_safety_user
DB_PASSWORD=your_password
ZENODO_TOKEN=your_token
2.	Database Architecture & Shared Archive
a.	Shared Data & Database Archive (Google Drive): https://drive.google.com/drive/folders/1O3lFLSpzZlNkmJ_LiqK80MuZ-S3xj8XJ?usp=drive_link
b.	MongoDB (food_safety_ai.raw_rasff): 91,024 unique RASFF notifications (57,278 Excel-only, 29,710 JSON-only, 4,036 Excel+JSON).
c.	PostgreSQL (food_safety_ai) - 4 schemas:
i.	raw: ingestion_log, eurostat_trade (249,882), faostat_pesticides (104,650), raw_efsa_general_exceedances (22,810), raw_efsa_import_exceedances (2,156), raw_efsa_border_controls (136), plus initial dim_country / dim_country_alias seeds.
ii.	integrated (reference layer): dim_country (250), dim_country_alias (1,143), dim_time (32 quarters, 2019-Q1–2026-Q4), dim_commodity (86 HS-4 + 0600–1400 chapter sentinels), and zenodo_crosswalk (206 EFSA matrix_code mappings).
iii.	staging: faostat_pesticides (3,141), eurostat_monthly (86,068), efsa_exceedances (15,048), efsa_border_controls (61), and rasff_alerts (10,572).
iv.	integrated (fact layer): fact_faostat_annual, fact_trade_quarterly, fact_efsa_annual, and fact_alerts_quarterly.
v.	analytics: mart_quarterly_risk (30,352 active route-quarters: 6,140 WARMUP, 14,251 TRAIN, 4,953 VAL, 5,008 BACKTEST), model_risk_scores, and backtest_evaluation.
d.	Restore MongoDB Locally (if using raw_rasff.archive):
bash
i.	mongorestore --archive="data/db_dumps/raw_rasff.archive" –gzip
ii.	createdb -U postgres -h localhost food_safety_ai
iii.	pg_restore -U postgres -h localhost -d food_safety_ai --no-owner --no-privileges "data/db_dumps/food_safety_ai.dump"

3.	End-to-End Execution Order
a.	Stage 1 - Raw Data Ingestion
i.	01_Faostat_Ingestion.ipynb → loads FAOSTAT Pesticides Use (RP) into raw.faostat_pesticides.
ii.	02_Eurostat_Ingestion.ipynb → loads Eurostat Comext (DS-045409) into raw.eurostat_trade.
iii.	Raw_Rasff_Xls_Ingestion.ipynb → downloads rasff_pre_2021.xlsx (61,314 Excel docs) into MongoDB and fetches the post-2020 RASFF Window index (rasff_notifications_complete.json, 33,774 records).
iv.	Raw_Rasff_JSON_Ingestion_Batch.ipynb → fetches individual RASFF detail JSONs (33,746 valid files) into data/raw/rasff_detailed_notifications/.
v.	Rasff_Json_Ingestion.ipynb → merges detail JSONs into MongoDB (91,024 total documents).
vi.	Raw_Efsa_Ingestion.ipynb → downloads the 2021–2024 EFSA pesticide monitoring workbooks from Zenodo into data/raw/efsa/.
vii.	Efsa_Ingestion.ipynb → loads the four EFSA workbooks into raw.raw_efsa_*.
viii.	Data_Profiling_Euro_Fao_tbl.ipynb & Audit.ipynb → verify raw row counts, date ranges, and schema coverage.

b.	Stage 2 - Warehouse Build (SQL + Python)
i.	Run the schema creation .sql script (raw, staging, integrated, analytics).
ii.	Run the raw, integrated, staging, and analytics DDL .sql scripts.
iii.	Run Helper.ipynb → generates data/mappings/efsa_evaluation_lookup.csv and data/mappings/rasff_hazard_category_lookup.csv.
iv.	Run Raw_to_Integrated_Ingestion.ipynb → populates integrated.dim_* and integrated.zenodo_crosswalk.
v.	Run Integrated_to_Staging_Ingestion.ipynb → standardizes and loads all five staging.* tables.
vi.	Run the validation & TWN M49 patch .sql script, then run the Phase 5 build .sql script to populate integrated.fact_* and analytics.mart_quarterly_risk (30,352 rows).
vii.	Run Export_ML_Handoff.ipynb → exports mart_quarterly_risk.csv, dim_country.csv, and dim_commodity_hs2.csv to data/handoff/.

c.	Stage 3 - Modeling & Dashboard
i.	Run the baseline, ablation, XGBoost, HGAM, and SHAP evaluation notebooks to generate 2025 backtest rankings and diagnostics.
ii.	Launch the Streamlit dashboard from the project root:
bash
1.	python -m streamlit run dashboard/app.py

Optional PostgreSQL persistence: set FOOD_SAFETY_DB_URL in your shell before launching. The dashboard reads the frozen model configuration and falls back to CSV when no database connection is configured. It displays retrospective 2025 backtest estimates, not live forecasts.


