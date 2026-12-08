-- Reconciliation: total billable and non-billable hours per month in the fact
-- must equal the raw source table. Returns the months that do not match.
with src as (
    select
        cast({{ dbt.date_trunc('month', dbt.safe_cast('DATE', api.Column.translate_type('date'))) }} as date) as month_start_date,
        sum(BILLABLE_HOURS)         as billable_hours,
        sum(TABLE_NONBILLABLEHOURS) as non_billable_hours
    from {{ source('raw', 'non_billable_hours') }}
    group by 1
),
mart as (
    select month_start_date,
           sum(billable_hours)     as billable_hours,
           sum(non_billable_hours) as non_billable_hours
    from {{ ref('fact_hr_monthly') }}
    group by 1
)
select coalesce(s.month_start_date, m.month_start_date) as month_start_date,
       s.billable_hours as src_billable, m.billable_hours as mart_billable,
       s.non_billable_hours as src_non_billable, m.non_billable_hours as mart_non_billable
from src s
full outer join mart m on m.month_start_date = s.month_start_date
where abs(coalesce(s.billable_hours, 0) - coalesce(m.billable_hours, 0)) > 0.01
   or abs(coalesce(s.non_billable_hours, 0) - coalesce(m.non_billable_hours, 0)) > 0.01
