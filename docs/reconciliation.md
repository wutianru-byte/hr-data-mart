# Reconciliation

## 1. Mart vs raw source (automated, every `dbt build`)

| Test | Checks |
|---|---|
| `assert_fact_hours_reconcile_to_source` | billable and non-billable hours per month: `fact_hr_monthly` = `RAW.NON_BILLABLE_HOURS` |
| `assert_fact_payroll_reconciles_to_source` | payroll per consultant per month: `fact_hr_monthly` = `RAW.PAYROLL` |
| `assert_headcount_matches_source_events` | month-end headcount: `sum(headcount_flag)` = count computed independently from the raw Hire/Layoff events |

All three passed on the baseline load (Jan–Jun 2024) and again after appending the update batch (Jul–Dec 2024): `PASS=102 ERROR=0` both times.

## 2. Snowflake vs DuckDB (same dbt code, two engines)

Monthly summary after the update batch, run on 2026-12-08:

```sql
SELECT d.year_month, SUM(headcount_flag) AS headcount,
       ROUND(SUM(billable_hours)/SUM(available_hours), 3) AS utilization,
       SUM(is_hire_month) AS hires, SUM(is_termination_month) AS terms,
       SUM(is_promotion_month) AS promos, ROUND(SUM(payroll_amount)) AS payroll
FROM fact_hr_monthly f JOIN dim_date d USING (date_key)
GROUP BY 1 ORDER BY 1;
```

| year_month | headcount | utilization | hires | terms | promos | payroll |
|---|---|---|---|---|---|---|
| 2024-01 | 108 | 0.737 | 0 | 0 | 0 | 1,030,875 |
| 2024-02 | 108 | 0.743 | 0 | 0 | 0 | 1,030,875 |
| 2024-03 | 106 | 0.745 | 0 | 2 | 0 | 1,025,004 |
| 2024-04 | 104 | 0.735 | 0 | 2 | 0 | 1,005,475 |
| 2024-05 | 104 | 0.763 | 0 | 0 | 0 | 993,042 |
| 2024-06 | 104 | 0.757 | 0 | 0 | 0 | 993,042 |
| 2024-07 | 105 | 0.739 | 1 | 0 | 6 | 1,005,167 |
| 2024-08 | 105 | 0.716 | 1 | 1 | 1 | 1,009,643 |
| 2024-09 | 107 | 0.730 | 2 | 0 | 0 | 1,016,208 |
| 2024-10 | 107 | 0.733 | 1 | 1 | 6 | 1,021,762 |
| 2024-11 | 108 | 0.739 | 1 | 0 | 1 | 1,033,417 |
| 2024-12 | 107 | 0.632 | 0 | 1 | 0 | 1,313,801 |

Snowflake (`HR_DW.ANALYTICS`) and DuckDB (`dbt/local`) returned identical values in all 12 rows and 6 measures.

## 3. Totals that tie out

| Check | Expected | Mart |
|---|---|---|
| Hires Jul–Dec | 6 hire events in the update batch | 1+1+2+1+1 = 6 |
| Terminations | 7 layoff events | 2+2+1+1+1 = 7 |
| Promotions | 14 promotion events | 6+1+6+1 = 14 |
| Headcount Dec | 108 + 6 hires − 7 layoffs = 107 | 107 |

## 4. Power BI (DAX) vs dbt mart (SQL)

All 16 DAX measures were evaluated in Power BI DAX query view (no filters, full year 2024) and compared with the same metrics computed in SQL on the dbt mart:

| Measure | DAX | SQL / expected |
|---|---|---|
| Headcount (Dec month-end) | 107 | 107 |
| Avg Headcount | 106.08 | 106.08 |
| Headcount MoM % | -0.93% | 108 → 107 = -0.93% |
| Utilization % | 73.06% | 73.06% |
| Utilization YTD | 73.06% | 73.06% |
| Hires / Terminations / Promotions | 6 / 7 / 14 | 6 / 7 / 14 |
| Attrition Rate | 6.60% | 7 / 106.08 |
| Promotion Rate | 13.20% | 14 / 106.08 |
| Payroll | 12,478,310.23 | 12,478,310 |
| Avg Annual Salary | 114,582.03 | 114,582 |

Monthly `Utilization %` from DAX matched the SQL monthly summary in section 2 in all 12 months.

**Defect found and fixed:** the first version of `Utilization MoM pp` returned -0.80 pp with no filter instead of -10.62 pp (Dec vs Nov). With a multi-month filter context the "current" side was full-year utilization, not the last month's. The measure now pins both sides to single months (`CALCULATE(..., DIM_DATE[MONTH_START_DATE] = CurMonth)`); after the fix Dec 2024 = -10.62 pp and every month matches the SQL month-over-month difference.
