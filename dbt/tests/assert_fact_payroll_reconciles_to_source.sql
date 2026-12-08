-- Reconciliation: payroll per consultant per month in the fact equals the source.
with src as (
    select CONSULTANTID as consultant_id,
           cast({{ dbt.date_trunc('month', dbt.safe_cast('PAYMENT_DATE', api.Column.translate_type('date'))) }} as date) as month_start_date,
           sum(AMOUNT) as amount
    from {{ source('raw', 'payroll') }}
    group by 1, 2
)
select s.consultant_id, s.month_start_date, s.amount as src_amount, f.payroll_amount as mart_amount
from src s
left join {{ ref('fact_hr_monthly') }} f
  on f.consultant_id = s.consultant_id and f.month_start_date = s.month_start_date
where f.payroll_amount is null or abs(s.amount - f.payroll_amount) > 0.01
