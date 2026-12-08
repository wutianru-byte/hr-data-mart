"""
Load the synthetic CSVs into a local DuckDB file with the same RAW layout as
Snowflake (schema RAW, same column names and types), so the dbt project can be
run without a Snowflake account.

    python scripts/load_duckdb.py            # baseline only
    python scripts/load_duckdb.py --update   # baseline + update batch (appended)
"""
import argparse
from pathlib import Path

import duckdb

ROOT = Path(__file__).resolve().parents[1]
DB = ROOT / "dbt" / "local" / "hr_dw.duckdb"

TABLES = {
    "BUSINESSUNIT": {"BUSINESSUNITID": "BIGINT", "BUSINESS_UNIT_NAME": "VARCHAR"},
    "TITLE": {"TITLEID": "VARCHAR", "TITLE_NAME": "VARCHAR"},
    "CONSULTANT": {
        "CONSULTANTID": "VARCHAR", "BUSINESSUNITID": "BIGINT", "FIRST_NAME": "VARCHAR",
        "LAST_NAME": "VARCHAR", "EMAIL": "VARCHAR", "CONTACT": "VARCHAR",
        "HIRE_YEAR": "BIGINT", "LAST_UPDATE": "VARCHAR",
    },
    "CONSULTANTTITLEHISTORY": {
        "RECORDID": "BIGINT", "CONSULTANTID": "VARCHAR", "TITLEID": "VARCHAR",
        "START_DATE": "VARCHAR", "EVENT_TYPE": "VARCHAR", "SALARY": "DECIMAL(12,2)",
        "LAST_UPDATE": "VARCHAR",
    },
    "NON_BILLABLE_HOURS": {
        "CONSULTANTID": "VARCHAR", "DATE": "VARCHAR", "BILLABLE_HOURS": "DECIMAL(8,1)",
        "TABLE_NONBILLABLEHOURS": "DECIMAL(8,1)", "YEARMONTH": "BIGINT",
    },
    "PAYROLL": {
        "RECORDID": "BIGINT", "CONSULTANTID": "VARCHAR", "AMOUNT": "DECIMAL(12,2)",
        "PAYMENT_DATE": "VARCHAR",
    },
}


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--update", action="store_true", help="also append data/update")
    args = ap.parse_args()

    DB.parent.mkdir(parents=True, exist_ok=True)
    if DB.exists():
        DB.unlink()
    con = duckdb.connect(str(DB))
    con.execute("CREATE SCHEMA raw")
    batches = ["baseline"] + (["update"] if args.update else [])
    for table, cols in TABLES.items():
        col_sql = ", ".join(f'"{c}" {t}' for c, t in cols.items())
        con.execute(
            f'CREATE TABLE raw."{table}" ({col_sql}, "_SOURCE_FILE" VARCHAR, "_LOADED_AT" TIMESTAMPTZ)'
        )
        for b in batches:
            f = ROOT / "data" / b / f"{table}.csv"
            if not f.exists():
                continue
            types = ", ".join(f"'{c}': '{t}'" for c, t in cols.items())
            con.execute(
                f'INSERT INTO raw."{table}" SELECT *, \'{b}/{table}.csv\', now() '
                f"FROM read_csv('{f}', header=true, columns={{{types}}})"
            )
        n = con.execute(f'SELECT COUNT(*) FROM raw."{table}"').fetchone()[0]
        print(f"{table:24s} {n:6d}")
    con.close()


if __name__ == "__main__":
    main()
