# EU Food Safety Early-Warning Pipeline

## Shared MongoDB Database (`food_safety_ai.raw_rasff`)
* **Google Drive Download (`raw_rasff.archive`):** <https://drive.google.com/drive/folders/1O3lFLSpzZlNkmJ_LiqK80MuZ-S3xj8XJ?usp=drive_link>
* **Total Documents:** `91,024` unique RASFF notifications (`57,278` Excel-only, `29,710` JSON-only, `4,036` Excel+JSON)
* **Active Text Index:** `idx_rasff_subject_text`
* **Full Document Schema:** See [`docs/raw_rasff_schema.json`](docs/raw_rasff_schema.json)

### Quick Restore
1. Download `raw_rasff.archive` from Google Drive into `data/db_dumps/raw_rasff.archive`.
2. Run in terminal:
   ```bash
   mongorestore --archive="data/db_dumps/raw_rasff.archive" --gzip
   ```
