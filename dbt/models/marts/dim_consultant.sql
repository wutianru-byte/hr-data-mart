-- Consultant dimension (Type 1: current attributes).
-- Title and salary history live in fact_hr_monthly (title_key, annual_salary per month).
with current_title as (
    select consultant_id, title_id, annual_salary
    from {{ ref('stg_title_history') }}
    qualify row_number() over (
        partition by consultant_id order by event_date desc, record_id desc
    ) = 1
)
select
    {{ dbt.hash('c.consultant_id') }}                 as consultant_key,
    c.consultant_id,
    c.first_name,
    c.last_name,
    c.first_name || ' ' || c.last_name                as full_name,
    c.email,
    c.business_unit_id,
    c.hire_year,
    e.hire_date,
    e.termination_date,
    case when e.termination_date is null then 'Active' else 'Terminated' end as employment_status,
    ct.title_id                                       as current_title_id,
    ct.annual_salary                                  as current_annual_salary
from {{ ref('stg_consultant') }} c
left join {{ ref('int_consultant_employment') }} e on e.consultant_id = c.consultant_id
left join current_title ct on ct.consultant_id = c.consultant_id
