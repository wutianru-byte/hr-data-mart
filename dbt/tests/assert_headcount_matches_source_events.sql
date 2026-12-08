-- Month-end headcount in the fact equals an independent count from the raw
-- event log: hired on/before month end and not laid off on/before month end.
with ev as (
    select CONSULTANTID as consultant_id,
           min(case when EVENT_TYPE = 'Hire'   then {{ dbt.safe_cast('START_DATE', api.Column.translate_type('date')) }} end) as hire_date,
           max(case when EVENT_TYPE = 'Layoff' then {{ dbt.safe_cast('START_DATE', api.Column.translate_type('date')) }} end) as termination_date
    from {{ source('raw', 'consultanttitlehistory') }}
    group by 1
),
src as (
    select d.month_start_date, count(*) as headcount
    from {{ ref('dim_date') }} d
    join ev on ev.hire_date <= d.month_end_date
           and (ev.termination_date is null or ev.termination_date > d.month_end_date)
    where d.month_start_date in (select distinct month_start_date from {{ ref('fact_hr_monthly') }})
    group by 1
),
mart as (
    select month_start_date, sum(headcount_flag) as headcount
    from {{ ref('fact_hr_monthly') }}
    group by 1
)
select s.month_start_date, s.headcount as src_headcount, m.headcount as mart_headcount
from src s
left join mart m on m.month_start_date = s.month_start_date
where m.headcount is null or s.headcount <> m.headcount
