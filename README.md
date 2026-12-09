# EU Food Safety Early-Warning Pipeline

## 1. Shared MongoDB Database (`food_safety_ai.raw_rasff`)
* **Google Drive Download (`raw_rasff.archive`):** <https://drive.google.com/drive/folders/1O3lFLSpzZlNkmJ_LiqK80MuZ-S3xj8XJ?usp=drive_link>
* **Contents:** `91,024` unique RASFF notifications (`57,278` Excel-only, `29,710` JSON-only, `4,036` Excel+JSON) + `idx_rasff_subject_text` index
* **Document Schema:** [`docs/raw_rasff_schema.json`](docs/raw_rasff_schema.json)

### Restore MongoDB Locally
1. Download `raw_rasff.archive` into `data/db_dumps/raw_rasff.archive`.
2. Run:
   ```bash
   mongorestore --archive="data/db_dumps/raw_rasff.archive" --gzip
   ```

---

## 2. Shared PostgreSQL Database (`food_safety_ai`)
* **Google Drive Download (`food_safety_ai_pg.dump`):** <https://drive.google.com/drive/folders/1O3lFLSpzZlNkmJ_LiqK80MuZ-S3xj8XJ?usp=drive_link>
* **Tables Included:**
  * `public.dim_country` (`250` canonical ISO-3 / ISO-2 / UN M49 countries)
  * `public.dim_country_alias` (`452` verified RASFF & EFSA raw country mappings)
  * `public.raw_efsa_general_exceedances` (`4,083` rows — `2024ARPR` Table 2.2)
  * `public.raw_efsa_border_controls` (`77` rows — `2024ARPR` Table 2.4)
  * `public.raw_efsa_import_exceedances` (`2,156` rows — `2024ARPR` Table 2.5)
* **SQL Schema DDL:** [`sql/01_efsa_dim_country_schema.sql`](sql/01_efsa_dim_country_schema.sql)

### Restore PostgreSQL Locally
1. Create an empty database named `food_safety_ai` in PostgreSQL (`CREATE DATABASE food_safety_ai;`).
2. Download `food_safety_ai_pg.dump` into `data/db_dumps/food_safety_ai_pg.dump`.
3. Run:
   ```bash
   pg_restore -U postgres -h localhost -d food_safety_ai --no-owner --no-privileges "data/db_dumps/food_safety_ai_pg.dump"
   ```

# EU Food Safety dashboard
Place the dashboard folder inside the existing project root alongside data/ and notebooks/.
Run notebooks 01–10 first. From the project root:

    python -m pip install -r dashboard/requirements.txt
    python -m streamlit run dashboard/app.py

Optional PostgreSQL: set FOOD_SAFETY_DB_URL in the shell (same connection as Notebook 10), and enable database persistence in Notebook 10. The app reads the frozen model/configuration and falls back to CSV. No credentials are embedded. The dashboard shows retrospective 2025 estimates, not live forecasts.
