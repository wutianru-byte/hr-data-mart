-- HR monthly snapshot fact.
-- Grain: one row per consultant per month (employed at least one day, or with activity).
--
-- Additivity:
--   billable / non-billable / total / available hours, payroll_amount : additive
--   headcount_flag, active_flag   : additive across consultants, NOT across months
--   annual_salary                 : non-additive (average it)
--   utilization_rate              : non-additive; re-aggregate as sum(billable) / sum(available)
with hours as (
    select consultant_id, month_start_date,
           sum(billable_hours)     as billable_hours,
           sum(non_billable_hours) as non_billable_hours
    from {{ ref('stg_hours') }}
    group by consultant_id, month_start_date
),
payroll as (
    select consultant_id, month_start_date, sum(amount) as payroll_amount
    from {{ ref('stg_payroll') }}
    group by consultant_id, month_start_date
),
promotions as (
    select distinct
        consultant_id,
        cast({{ dbt.date_trunc('month', 'event_date') }} as date) as month_start_date
    from {{ ref('stg_title_history') }}
    where event_type = 'Promotion'
),
base as (
    select
        cm.consultant_id,
        cm.month_start_date,
        cm.month_end_date,
        cm.days_in_month,
        cm.employed_days,
        cm.hire_date,
        cm.termination_date,
        c.business_unit_id,
        c.hire_year,
        t.title_id,
        t.annual_salary,
        coalesce(h.billable_hours, 0)      as billable_hours,
        coalesce(h.non_billable_hours, 0)  as non_billable_hours,
        coalesce(p.payroll_amount, 0)      as payroll_amount,
        case when pr.consultant_id is not null then 1 else 0 end as is_promotion_month
    from {{ ref('int_consultant_months') }} cm
    left join {{ ref('stg_consultant') }} c on c.consultant_id = cm.consultant_id
    left join {{ ref('int_title_effective_monthly') }} t
           on t.consultant_id = cm.consultant_id and t.month_start_date = cm.month_start_date
    left join hours h    on h.consultant_id = cm.consultant_id and h.month_start_date = cm.month_start_date
    left join payroll p  on p.consultant_id = cm.consultant_id and p.month_start_date = cm.month_start_date
    left join promotions pr on pr.consultant_id = cm.consultant_id and pr.month_start_date = cm.month_start_date
)
select
    {{ dbt.hash("b.consultant_id || '|' || cast(b.month_start_date as " ~ dbt.type_string() ~ ")") }} as hr_monthly_key,
    {{ dbt.hash('b.consultant_id') }}                  as consultant_key,
    {{ dbt.hash('b.title_id') }}                       as title_key,
    {{ dbt.hash('b.business_unit_id') }}               as business_unit_key,
    d.date_key,
    b.consultant_id,
    b.title_id,
    b.month_start_date,

    -- hours
    b.billable_hours,
    b.non_billable_hours,
    b.billable_hours + b.non_billable_hours            as total_hours,
    round({{ var('standard_monthly_hours') }} * b.employed_days / b.days_in_month, 1) as available_hours,
    case when b.employed_days > 0
         then round(b.billable_hours / ({{ var('standard_monthly_hours') }} * b.employed_days / b.days_in_month), 4)
    end                                                as utilization_rate,

    -- compensation
    b.annual_salary,
    b.payroll_amount,

    -- workforce flags
    b.employed_days,
    case when b.employed_days > 0 then 1 else 0 end    as active_flag,
    case when b.hire_date <= b.month_end_date
          and (b.termination_date is null or b.termination_date > b.month_end_date)
         then 1 else 0 end                             as headcount_flag,
    -- A 'Hire' event dated 2024-01-01 for someone whose HIRE_YEAR is earlier is the
    -- start of the data window, not a real hire. Only count hires in their hire year.
    case when b.hire_date between b.month_start_date and b.month_end_date
          and extract(year from b.hire_date) = b.hire_year
         then 1 else 0 end                             as is_hire_month,
    case when b.termination_date between b.month_start_date and b.month_end_date
         then 1 else 0 end                             as is_termination_month,
    b.is_promotion_month
from base b
join {{ ref('dim_date') }} d on d.month_start_date = b.month_start_date
