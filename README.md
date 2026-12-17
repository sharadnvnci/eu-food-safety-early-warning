# Risk Ranking of EU Food-Safety Alerts Using Trade Patterns and Historical Risk Indicators

Quarterly pesticide-alert risk ranking for non-EU plant-import routes (HS Chapters 06–14, 2020–2025) combining RASFF alerts, Eurostat Comext trade flows, EFSA official pesticide monitoring/border controls, and FAOSTAT national pesticide use.
* **Github link: ** [GitHub Link](https://github.com/sharadnvnci/eu-food-safety-early-warning)
---

## 1. Prerequisites & Environment Setup

* **Python:** 3.11+
* **Databases:** PostgreSQL 15+ and MongoDB 7+
* **R (required for HGAM modeling):** R 4.3+ with `mgcv` installed and `Rscript` available on the system `PATH`

### a. Install Python dependencies
Run from the project root:
```bash
python -m pip install -r requirements.txt
```
*(Core ML and dashboard libraries include `pandas`, `numpy`, `matplotlib`, `scikit-learn`, `xgboost`, `shap`, and `streamlit`.)*

### b. Create a `.env` file
Create a `.env` file in the project root with the following variables:
```env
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
```

---

## 2. Database Architecture & Shared Archive

* **Shared Data & Database Archive:** [Google Drive Link](https://drive.google.com/drive/folders/1TJUJCDhp-zJ9qWYvla8fri_crBX3jiDL?usp=drive_link)
* **MongoDB (`food_safety_ai.raw_rasff`):** 91,024 unique RASFF notifications (57,278 Excel-only, 29,710 JSON-only, 4,036 Excel+JSON).
* **PostgreSQL (`food_safety_ai`) — 4 schemas:**
  * **`raw`:** `ingestion_log`, `eurostat_trade` (249,882), `faostat_pesticides` (104,650), `raw_efsa_general_exceedances` (22,810), `raw_efsa_import_exceedances` (2,156), `raw_efsa_border_controls` (136), plus initial `dim_country` / `dim_country_alias` seeds.
  * **`integrated` (reference layer):** `dim_country` (250), `dim_country_alias` (1,143), `dim_time` (32 quarters, 2019-Q1–2026-Q4), `dim_commodity` (86 HS-4 + `0600`–`1400` chapter sentinels), and `zenodo_crosswalk` (206 EFSA `matrix_code` mappings).
  * **`staging`:** `faostat_pesticides` (3,141), `eurostat_monthly` (86,068), `efsa_exceedances` (15,048), `efsa_border_controls` (61), and `rasff_alerts` (10,572).
  * **`integrated` (fact layer):** `fact_faostat_annual`, `fact_trade_quarterly`, `fact_efsa_annual`, and `fact_alerts_quarterly`.
  * **`analytics`:** `mart_quarterly_risk` (30,352 active route-quarters: 6,140 WARMUP, 14,251 TRAIN, 4,953 VAL, 5,008 BACKTEST), `model_risk_scores`, and `backtest_evaluation`.

### Restore Databases Locally (Optional)
If using the database dumps:
```bash
mongorestore --archive="data/db_dumps/raw_rasff.archive" --gzip
createdb -U postgres -h localhost food_safety_ai
pg_restore -U postgres -h localhost -d food_safety_ai --no-owner --no-privileges "data/db_dumps/food_safety_ai.dump"
```

---

## 3. End-to-End Execution Order

### Stage 1 — Raw Data Ingestion
1. `01_Faostat_Ingestion.ipynb` → loads FAOSTAT Pesticides Use (RP) into `raw.faostat_pesticides`.
2. `02_Eurostat_Ingestion.ipynb` → loads Eurostat Comext (DS-045409) into `raw.eurostat_trade`.
3. `Raw_Rasff_Xls_Ingestion.ipynb` → downloads `rasff_pre_2021.xlsx` (61,314 Excel docs) into MongoDB and fetches the post-2020 RASFF Window index (`rasff_notifications_complete.json`, 33,774 records).
4. `Raw_Rasff_JSON_Ingestion_Batch.ipynb` → fetches individual RASFF detail JSONs (33,746 valid files) into `data/raw/rasff_detailed_notifications/`.
5. `Rasff_Json_Ingestion.ipynb` → merges detail JSONs into MongoDB (91,024 total documents).
6. `Raw_Efsa_Ingestion.ipynb` → downloads the 2021–2024 EFSA pesticide monitoring workbooks from Zenodo into `data/raw/efsa/`.
7. `Efsa_Ingestion.ipynb` → loads the four EFSA workbooks into `raw.raw_efsa_*`.
8. `Data_Profiling_Euro_Fao_tbl.ipynb`, `Audit.ipynb`, and `raw_audit_verification.sql` → verify raw row counts, date ranges, and schema coverage.

### Stage 2 — Warehouse Build (SQL + Python)
1. **Create schemas:** Run `create_schema.sql` to create `raw`, `staging`, `integrated`, and `analytics`.
2. **Create tables (DDL):**
   * Run `create_raw_tables.sql` (`raw.ingestion_log`, `raw.eurostat_trade`, `raw.faostat_pesticides`).
   * Run `raw_efsa_and_seeds_dump.sql` (`raw_efsa_*` and initial country seed tables; ensure tables reside in the `raw` schema).
   * Run `integrated_tables.sql` (`integrated.dim_*`, `integrated.zenodo_crosswalk`, and `integrated.fact_*`).
   * Run `staging_tables.sql` (all 5 `staging.*` tables).
   * Run `analytics.sql` (`analytics.mart_quarterly_risk`, `analytics.model_risk_scores`, and `analytics.backtest_evaluation`).
3. **Generate lookup mappings:** Run `Helper.ipynb` → generates `data/mappings/efsa_evaluation_lookup.csv` and `data/mappings/rasff_hazard_category_lookup.csv`.
4. **Load dimensions:** Run `Raw_to_Integrated_Ingestion.ipynb` → populates `integrated.dim_*` and `integrated.zenodo_crosswalk`.
5. **Load staging tables:** Run `Integrated_to_Staging_Ingestion.ipynb` → standardizes and loads all five `staging.*` tables.
6. **Build facts & analytics mart:**
   * Run `validation_TWN_M49_patch.sql` → runs validation checks and patches Taiwan (`TWN` M49 `'158'`) in `integrated.dim_country` and `staging.faostat_pesticides`.
   * Run `phase5_warehouse_build.sql` → populates all four `integrated.fact_*` tables and `analytics.mart_quarterly_risk` (30,352 rows).
7. **Export ML handoff files:** Run `Export_ML_Handoff.ipynb` → exports `mart_quarterly_risk.csv`, `dim_country.csv`, and `dim_commodity_hs2.csv` to `data/handoff/`.

### Stage 3 — Machine Learning, Risk Ranking & Evaluation
1. **Verify ML handoff exports:** Ensure the following files exist in `data/handoff/`:
   * `mart_quarterly_risk.csv`
   * `dim_country.csv`
   * `dim_commodity_hs2.csv`
2. **Execute ML notebooks in strict numerical order (`01` through `10`):**
   * `01_data_validation_and_integration.ipynb` → validates the quarterly risk mart, integrates country and commodity dimensions, and verifies data quality and temporal consistency.
   * `02_exploratory_data_analysis.ipynb` → analyses notification prevalence, historical risk patterns, trade indicators, country and commodity distributions, missing values, and temporal trends.
   * `03_feature_engineering_and_preprocessing.ipynb` → constructs model features, defines experimental configurations (`E1`–`E4`), and prepares chronological training, validation, and backtesting datasets.
   * `04_historical_risk_baseline.ipynb` → implements historical RASFF risk-ranking baselines and evaluates their predictive performance.
   * `05_hgam_model.ipynb` → trains and evaluates Hierarchical Generalised Additive Models (HGAMs) using R and `mgcv` across the four experimental feature configurations.
   * `06_xgboost_model.ipynb` → trains and evaluates XGBoost classifiers across the same experimental feature configurations.
   * `07_feature_ablation_analysis.ipynb` → compares HGAM and XGBoost performance on the 2024 validation dataset and evaluates the incremental contribution of complementary data sources.
   * `08_model_evaluation_and_backtesting.ipynb` → evaluates the selected baseline, HGAM, and XGBoost configurations on the independent 2025 backtesting dataset, generates performance metrics, and performs error analysis.
   * `09_model_explainability.ipynb` → generates SHAP feature importance, individual prediction explanations, and HGAM diagnostics.
   * `10_risk_prioritisation_and_dashboard.ipynb` → generates quarterly risk rankings, monitoring priority categories, dashboard configuration, and supporting outputs.

#### Modeling Methodology & Evaluation Design
* **Experimental Feature Configurations:**
  * **E1:** Historical RASFF notification indicators
  * **E2:** E1 + Eurostat import indicators
  * **E3:** E2 + EFSA pesticide residue indicators
  * **E4:** E3 + FAOSTAT pesticide usage indicators
* **Temporal Evaluation Strategy:**
  * **2020:** Historical feature warm-up
  * **2021–2023:** Model training
  * **2024:** Validation, feature ablation, and model selection
  * **2025:** Independent retrospective backtesting *(must not be used for model training, feature selection, or hyperparameter tuning)*

### Stage 4 — Risk Prioritisation & Dashboard Execution
1. **Generate dashboard artifacts:** Complete `10_risk_prioritisation_and_dashboard.ipynb` to produce quarterly risk rankings, monitoring priorities, frozen model configuration, and dashboard datasets.
2. **Risk priority classification tiers:**
   * **Critical:** Highest-ranked 5% of routes
   * **High:** Next 5% of routes
   * **Medium:** Next 10% of routes
   * **Low:** Remaining 80% of routes
3. **Set up and launch the Streamlit dashboard:**
   ```bash
   cd eu-food-safety-early-warning
   python3 -m venv .venv
   source .venv/bin/activate
   pip install -r dashboard/requirements.txt
   python -m streamlit run dashboard/app.py
   ```
4. **Access & stop the dashboard:**
   * Open `http://localhost:8501` in a web browser.
   * Press `Ctrl+C` in the terminal to stop the server.

> **Note on Optional PostgreSQL Persistence:** Set `FOOD_SAFETY_DB_URL` in your shell before executing the database persistence cells in Notebook 10 or launching the dashboard (`export FOOD_SAFETY_DB_URL="postgresql://username:password@localhost:5432/database_name"`). The dashboard reads the frozen model configuration and falls back to CSV files when no database connection is configured.
>
> **Note on Dashboard Interpretation:** The dashboard displays retrospective 2025 backtesting estimates, not live forecasts. The generated risk scores support the prioritisation of country–commodity routes under limited monitoring capacity and should not be interpreted as confirmed contamination probabilities.

---

## 4. Pipeline Inputs, Intermediate Artefacts & Outputs

### Expected Inputs
* **External Data Sources:** FAOSTAT Pesticides Use (`RP` CSV), Eurostat Comext (`DS-045409` SDMX API), RASFF Window (pre-2021 `.xlsx` + REST API JSONs), and EFSA 2021–2024 Zenodo `.xlsx` workbooks.
* **Reference Nomenclature (`data/reference/`):** `harmonized-system.csv`, `sections.csv`, `hs6_commodity_map.json`, and `S1_list_entries_by_version_2010_2026.csv`.
* **Configuration:** `.env` (MongoDB and PostgreSQL credentials) and `requirements.txt` / `dashboard/requirements.txt`.

### Intermediate Artefacts
* **Raw Local Cache (`data/raw/`):** `rasff_pre_2021.xlsx`, `rasff_notifications_complete.json`, `rasff_detailed_notifications/*.json` (`33,746` files), and `efsa/*.xlsx` (`4` workbooks).
* **Lookup Mappings (`data/mappings/`):** `efsa_evaluation_lookup.csv` and `rasff_hazard_category_lookup.csv`.
* **Warehouse Layers (`food_safety_ai`):**
  * **MongoDB:** `raw_rasff` (`91,024` merged documents).
  * **PostgreSQL `raw`:** `ingestion_log`, `eurostat_trade` (`249,882`), `faostat_pesticides` (`104,650`), and `raw_efsa_*` (`25,102`).
  * **PostgreSQL `integrated` (reference):** `dim_country` (`250`), `dim_country_alias` (`1,143`), `dim_time` (`32`), `dim_commodity` (`86`), and `zenodo_crosswalk` (`206`).
  * **PostgreSQL `staging`:** `faostat_pesticides` (`3,141`), `eurostat_monthly` (`86,068`), `efsa_exceedances` (`15,048`), `efsa_border_controls` (`61`), and `rasff_alerts` (`10,572`).
  * **PostgreSQL `integrated` (facts):** `fact_faostat_annual`, `fact_trade_quarterly`, `fact_efsa_annual`, and `fact_alerts_quarterly`.
* **ML Handoff Snapshots (`data/handoff/`):** `mart_quarterly_risk.csv` (`30,352` rows), `dim_country.csv`, and `dim_commodity_hs2.csv`.

### Final Outputs
* **Analytics Mart & Scoring Tables (`analytics.*`):** `mart_quarterly_risk` (`30,352` lagged route-quarters), `model_risk_scores`, and `backtest_evaluation`.
* **Model & Evaluation Artefacts:** 2024 validation ablations (`E1`–`E4`), 2025 backtest metrics (`Recall@10%`, `Precision@10%`, `Lift@10%`, `NDCG@10%`, `AP`, `ROC-AUC`, `Brier Score`), SHAP feature attributions, and priority tier rankings (`Critical`, `High`, `Medium`, `Low`).
* **Interactive Dashboard:** Streamlit web application (`dashboard/app.py` running at `http://localhost:8501`).

