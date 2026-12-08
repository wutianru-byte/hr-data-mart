-- One row per consultant per month in which the consultant was employed for
-- at least one day OR has hours / payroll activity, limited to the months
-- that actually contain data.
with activity as (
    select consultant_id, month_start_date from {{ ref('stg_hours') }}
    union
    select consultant_id, month_start_date from {{ ref('stg_payroll') }}
),
data_window as (
    select min(month_start_date) as first_month, max(month_start_date) as last_month
    from activity
),
employed_months as (
    select e.consultant_id, d.month_start_date
    from {{ ref('int_consultant_employment') }} e
    cross join data_window w
    join {{ ref('dim_date') }} d
      on d.month_start_date between w.first_month and w.last_month
     and e.hire_date <= d.month_end_date
     and (e.termination_date is null or e.termination_date >= d.month_start_date)
),
consultant_months as (
    select consultant_id, month_start_date from employed_months
    union
    select consultant_id, month_start_date from activity
)
select
    cm.consultant_id,
    cm.month_start_date,
    d.month_end_date,
    d.days_in_month,
    e.hire_date,
    e.termination_date,
    -- days employed within the month (0 if only activity, no employment)
    case
        when e.hire_date > d.month_end_date
          or (e.termination_date is not null and e.termination_date < cm.month_start_date)
        then 0
        else {{ dbt.datediff(
                "case when e.hire_date > cm.month_start_date then e.hire_date else cm.month_start_date end",
                "case when e.termination_date is not null and e.termination_date < d.month_end_date then e.termination_date else d.month_end_date end",
                "day") }} + 1
    end as employed_days
from consultant_months cm
join {{ ref('dim_date') }} d on d.month_start_date = cm.month_start_date
left join {{ ref('int_consultant_employment') }} e on e.consultant_id = cm.consultant_id
