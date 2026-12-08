# Metric dictionary

All measures live in the `_Measures` table of the Power BI model (`powerbi/measures.dax`).
Grain of the fact table `FACT_HR_MONTHLY`: one row per consultant per month.
Values in the last column are for the full year 2024 with no filters (synthetic data) and match the dbt mart queried in SQL — see [reconciliation.md](reconciliation.md).

## Headcount

| Metric | Business definition | Calculation | Additivity | Source fields | Notes | 2024 |
|---|---|---|---|---|---|---|
| **Headcount** | Consultants employed at the end of the period | `SUM(headcount_flag)` for the **last month** in the filter context | Semi-additive: sums across business units and titles, not across months | `headcount_flag` = hired on/before month end and not terminated on/before month end | A consultant laid off during a month is not counted in that month's headcount | 107 |
| **Avg Headcount** | Average month-end headcount over the period | Average of monthly `SUM(headcount_flag)` | Non-additive | `headcount_flag` | Denominator for attrition and promotion rates | 106.08 |
| **Headcount MoM %** | Change in month-end headcount vs prior month | (Headcount − prior month) / prior month | Non-additive | — | Uses the last month in context | −0.9% (Dec) |

## Utilization

| Metric | Business definition | Calculation | Additivity | Source fields | Notes | 2024 |
|---|---|---|---|---|---|---|
| **Billable Hours** | Hours charged to clients | `SUM(billable_hours)` | Additive | `NON_BILLABLE_HOURS.BILLABLE_HOURS` (summed per consultant-month; source can hold several entries per month) | | 149,246 |
| **Available Hours** | Capacity | `SUM(available_hours)` | Additive | `available_hours` = 160 × days employed / days in month | **Assumption:** 160 h = 20 working days × 8 h (dbt var `standard_monthly_hours`, carried over from the course project). Prorated for mid-month hires and exits | 204,270 |
| **Utilization %** | Share of capacity spent on billable work | Billable Hours ÷ Available Hours | Non-additive | — | **Ratio of totals, never the average of row-level rates** | 73.1% |
| **Utilization MoM pp** | Change vs prior month, in percentage points | Utilization of last month in context − utilization of prior month | Non-additive | — | Both sides pinned to single months. The first version compared full-year with prior month; caught in DAX vs SQL reconciliation | −10.6 pp (Dec) |
| **Utilization YTD** | Year-to-date utilization | Utilization % from Jan of the year to the last month in context | Non-additive | — | Filters `DIM_DATE` directly; the date dimension is monthly, so built-in time intelligence is not used | 73.1% |
| **Utilization Target** | Target utilization | Constant 0.75 | — | — | **Assumption** for reporting (common consulting benchmark), not from source data. Used for target lines and the heatmap midpoint | 75% |

## Talent movement

| Metric | Business definition | Calculation | Additivity | Source fields | Notes | 2024 |
|---|---|---|---|---|---|---|
| **Hires** | New consultants who joined | `SUM(is_hire_month)` | Additive | `CONSULTANTTITLEHISTORY` 'Hire' event in the consultant's `HIRE_YEAR` | 'Hire' events dated 2024-01-01 for consultants with an earlier `HIRE_YEAR` are the start of the data window (opening headcount), not hires | 6 |
| **Terminations** | Consultants who left | `SUM(is_termination_month)` | Additive | 'Layoff' events | Source only records layoffs; voluntary exits are not distinguished | 7 |
| **Promotions** | Title changes upwards | `SUM(is_promotion_month)` | Additive | 'Promotion' events | **Attributed to the title after promotion** (a Senior → Lead promotion counts under Lead) | 14 |
| **Attrition Rate** | Exits relative to workforce size | Terminations ÷ Avg Headcount | Non-additive | — | Average (not period-end) headcount as denominator, so the rate is not distorted by exits during the period | 6.6% |
| **Promotion Rate** | Promotions relative to workforce size | Promotions ÷ Avg Headcount | Non-additive | — | Same denominator as attrition | 13.2% |

## Compensation

| Metric | Business definition | Calculation | Additivity | Source fields | Notes | 2024 |
|---|---|---|---|---|---|---|
| **Payroll** | Pay actually disbursed | `SUM(payroll_amount)` | Additive | `PAYROLL.AMOUNT` by payment month | Includes prorations and bonuses, so differs from annual salary / 12 | $12,478,310 |
| **Avg Annual Salary** | Average contracted annual salary | `AVERAGE(annual_salary)` over consultant-months | Non-additive | Salary on the latest title-history event on or before month end | Weighted by months employed | $114,582 |

## Definitions shared by all metrics

- **Effective title / salary for a month** = latest title-history event dated **on or before the last day of the month**. The original course model used the first day, which left mid-month hires without a title.
- **Business unit** = the consultant's current business unit (Type 1 dimension).
- **Formatting:** Hires, Terminations and Promotions use the format string `0;-0;` so that zero months show no data label.
