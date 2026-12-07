# Source data

The original project ran on a course database (USC ISE 558, Spring 2026) shared through
Snowflake as `CONSULTING_DB_INITIAL` (baseline) and `CONSULTING_DB_UPDATE` (incremental).
That data is not redistributable, so this repository uses **synthetic data** produced by
[`scripts/generate_source_data.py`](../scripts/generate_source_data.py) (deterministic, seed 558).

## What matches the original

| Aspect | Original | This repo |
|---|---|---|
| Table and column names | 6 HR source tables | identical |
| Column types | dates stored as TEXT, `CONSULTANTID` TEXT, `BUSINESSUNITID` NUMBER, `YEARMONTH` NUMBER | identical |
| Baseline row counts | CONSULTANT 108, CONSULTANTTITLEHISTORY 112, NON_BILLABLE_HOURS 658, PAYROLL 638, TITLE 6, BUSINESSUNIT 4 | identical |
| Value domains | titles T1–T6, 4 business units, `EVENT_TYPE` Hire 108 / Layoff 4 | identical |
| Baseline window | 2024-01 .. 2024-06 | identical |

**Everything else is synthetic:** names, salaries, hours, which consultants are laid off,
and the whole update batch. Findings in the report describe this synthetic data, not a real firm.

## Batches

| Folder | Mirrors | Content | Load as |
|---|---|---|---|
| `data/baseline/` | `CONSULTING_DB_INITIAL` | Jan–Jun 2024, 108 consultants, 4 layoffs, no promotions | initial load |
| `data/update/` | `CONSULTING_DB_UPDATE` | Jul–Dec 2024: 14 promotions, 6 hires, 3 layoffs, new hours and payroll | **append** (new rows only) |

Update batch row counts: CONSULTANT 6, CONSULTANTTITLEHISTORY 23, NON_BILLABLE_HOURS 654, PAYROLL 642.
`TITLE` and `BUSINESSUNIT` are static and only exist in the baseline.

## Tables

| Table | Columns |
|---|---|
| CONSULTANT | CONSULTANTID, BUSINESSUNITID, FIRST_NAME, LAST_NAME, EMAIL, CONTACT, HIRE_YEAR, LAST_UPDATE |
| CONSULTANTTITLEHISTORY | RECORDID, CONSULTANTID, TITLEID, START_DATE, EVENT_TYPE, SALARY, LAST_UPDATE |
| TITLE | TITLEID, TITLE_NAME |
| BUSINESSUNIT | BUSINESSUNITID, BUSINESS_UNIT_NAME |
| NON_BILLABLE_HOURS | CONSULTANTID, DATE, BILLABLE_HOURS, TABLE_NONBILLABLEHOURS, YEARMONTH |
| PAYROLL | RECORDID, CONSULTANTID, AMOUNT, PAYMENT_DATE |

## Behaviour built into the generator

These patterns exist because the generator puts them there. They are listed so that
nobody presents them as discoveries:

- Utilization depends on title (juniors billable-heavy, VPs low), plus a persistent
  per-consultant effect, monthly noise, a small May–June lift and a December dip.
- Promotion probability rises with H1 utilization and time in title, so promoted
  consultants have higher H1 utilization (0.82 vs 0.73) **by construction**.
- Layoffs are drawn from the lowest-utilization consultants.
- Payroll is annual salary / 12, prorated for partial months, plus a December bonus for about 35% of staff.
- About 20 consultant-months in the baseline (12 in the update) have hours split across two
  entries, so the hours table is **not unique per consultant-month**; the mart must aggregate.

## Known edge cases (useful for testing)

- **Mid-month hires** (C0110 on 2024-08-12, C0113 on 2024-10-21). The original
  `fact_hr_monthly` takes the title effective on the **first day** of the month, so these hire
  months get a NULL title and NULL salary. The original tests only checked `relationships`
  on `title_key` (not `not_null`), so this would have passed silently.
- **Mid-month promotions** (2024-08-19, 2024-11-11) take effect in the following month
  under the same rule. That is a definition choice to record in the metric dictionary.
- **Layoff month**: hours and payroll exist, but `HEADCOUNT_FLAG` = 0, because the flag
  requires employment through month end.
