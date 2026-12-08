# HR Data Mart & Workforce Analytics

Monthly HR data mart for a consulting firm: a dbt + Snowflake star schema for utilization, headcount,
compensation and talent movement, with a Power BI semantic layer on top (in progress).

> Originally built as my module of a team data-warehouse project (USC ISE 558, Spring 2026, Group 14);
> I owned the HR data mart. Team repo: [ise558-deliverable3-dbt](https://github.com/jiagehu330-droid/ise558-deliverable3-dbt).
> This repository is my standalone rebuild and extension. It runs on **synthetic source data**
> that replicates the course schema, because the course data is not redistributable. See [docs/source_data.md](docs/source_data.md).

## Report preview

![Overview page](screenshots/report_overview.png)

*Page 1 (Overview), connected to Snowflake through a read-only service user. Figures describe synthetic data.*

![Utilization page](screenshots/report_utilization.png)

*Page 2 (Utilization): utilization by title against the 75% target, title × month heatmap with a diverging scale centred on the target, and consultants below 60%.*

![Talent movement page](screenshots/report_talent.png)

*Page 3 (Talent movement): hires, exits and promotions by month and by title, and average salary by title.*

## Architecture

```
data/*.csv ──COPY──> HR_DW.RAW (6 source tables, dates as TEXT)
                         │  dbt
                         ▼
             ANALYTICS_STAGING  stg_* views: typing, parsing, renaming
                                int_* views: employment spans, consultant-month spine, effective title
                         ▼
             ANALYTICS          dim_consultant, dim_title, dim_business_unit, dim_date, fact_hr_monthly
                         ▼
             Power BI semantic model → HR report (in progress)
```

### dbt lineage (Snowsight Workspaces)

![dbt DAG](screenshots/dbt_dag.png)

## Star schema

| Table | Grain | Key columns |
|---|---|---|
| `fact_hr_monthly` | one row per consultant per month | billable / non-billable / available hours, utilization_rate, annual_salary, payroll_amount, headcount_flag, is_hire_month, is_termination_month, is_promotion_month |
| `dim_consultant` | consultant (Type 1) | name, business unit, hire / termination date, employment status, current title and salary |
| `dim_title` | title T1–T6 | title name, level rank |
| `dim_business_unit` | business unit | region name |
| `dim_date` | month | year, quarter, month; whole calendar years |

## What changed from the original course model

| Issue in the original | Fix in this rebuild |
|---|---|
| No staging layer; `TRY_TO_DATE` repeated in every model | `stg_*` views parse and type each source once |
| Effective title looked up **as of the 1st of the month**: mid-month hires got a NULL title, mid-month promotions applied a month late, and no test caught it | Title looked up **as of month end**; `not_null` test on `title_key` |
| No grain test on the fact | `unique_combination_of_columns(consultant_id, month_start_date)` |
| 160 available hours hard-coded, also for partial months | `standard_monthly_hours` var, prorated by days employed |
| `ROW_NUMBER()` surrogate keys change when rows are added | hash keys on natural keys, stable across reloads |
| Opening-balance 'Hire' events (2024-01-01) looked like hires | `is_hire_month` only counts hires in their `HIRE_YEAR` |
| Depended on a teammate's `dim_date` / `dim_business_unit` with hard-coded database names | self-contained, all sources via `source()` |
| One manual reconciliation query | three reconciliation tests (hours, payroll, headcount vs raw source) run on every build |

`dbt build` runs 14 models and 88 data tests. First build in Snowflake:

![dbt build: PASS=102](screenshots/dbt_build_pass.png)

## Run it

### Snowflake (Snowsight Workspaces)

| Step | What |
|---|---|
| 1 | Run `snowflake/01_setup.sql` (warehouse, database `HR_DW`, schemas, file format, stage, RAW tables) |
| 2 | Upload `data/baseline/*.csv` to stage `HR_DW.RAW.SRC_STAGE`, path `baseline`; run `snowflake/02_load_baseline.sql` |
| 3 | Run `snowflake/04_git_integration.sql`, create a workspace from this Git repo, open `dbt/`, profile `dev`, **Build** |
| 4 | Incremental demo: upload `data/update/*.csv` to path `update`, run `snowflake/03_load_update.sql`, **Build** again |

### Locally (DuckDB, no Snowflake account needed)

```bash
pip install pandas numpy duckdb dbt-duckdb
python scripts/load_duckdb.py            # add --update for Jul–Dec 2024
cd dbt && dbt build --profiles-dir local
```

## Repository

```
data/            synthetic source CSVs (baseline + update batch)
scripts/         data generator, DuckDB loader
snowflake/       setup, load, Git integration, Power BI service user
dbt/             staging → intermediate → marts, tests, Snowflake + DuckDB profiles
powerbi/         measures.dax (all DAX), DAX query-view script, hr_report.pbix
docs/            source data, metric dictionary, reconciliation
screenshots/     report pages, dbt lineage and build
```

## Power BI connection

Power BI connects to Snowflake as `PBI_SVC`, a `TYPE = SERVICE` user with key-pair authentication and a read-only role (`PBI_READER`: SELECT on `HR_DW.ANALYTICS` only), set up in `snowflake/05_powerbi_access.sql`. The human account uses MFA, which the Power BI connector cannot complete, and a service user should not have a password at all.

## Status

- [x] Synthetic source data: baseline (Jan–Jun 2024) + incremental batch (Jul–Dec 2024)
- [x] Load to Snowflake RAW
- [x] dbt project: staging → marts, 88 tests incl. reconciliation
- [x] Build in Snowflake (PASS=102)
- [x] Incremental load (Jul–Dec 2024) + Snowflake vs DuckDB reconciliation — see [docs/reconciliation.md](docs/reconciliation.md)
- [x] Power BI semantic model (star schema, 16 DAX measures in `powerbi/measures.dax`), DAX vs SQL reconciled
- [x] Report: Overview, Utilization, Talent movement
- [x] Metric dictionary — [docs/metric_dictionary.md](docs/metric_dictionary.md)
