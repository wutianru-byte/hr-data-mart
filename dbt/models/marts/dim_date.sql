-- Monthly date dimension. Covers whole calendar years around the data
-- (Jan of the first data year .. Dec of the last), so YTD / prior-period
-- calculations in the BI layer always have a complete year to work with.
with recursive activity as (
    select month_start_date from {{ ref('stg_hours') }}
    union all
    select month_start_date from {{ ref('stg_payroll') }}
),
bounds as (
    select
        cast({{ dbt.date_trunc('year', 'min(month_start_date)') }} as date) as first_month,
        cast({{ dbt.date_trunc('year', 'max(month_start_date)') }} as date) as last_year_start
    from activity
),
months as (
    select first_month as month_start_date, last_year_start from bounds
    union all
    select cast({{ dbt.dateadd('month', 1, 'month_start_date') }} as date), last_year_start
    from months
    where month_start_date < cast({{ dbt.dateadd('month', 11, 'last_year_start') }} as date)
),
final as (
    select
        month_start_date,
        cast({{ dbt.last_day('month_start_date', 'month') }} as date)      as month_end_date,
        extract(year from month_start_date)                                as calendar_year,
        extract(quarter from month_start_date)                             as calendar_quarter,
        extract(month from month_start_date)                               as month_number
    from months
)
select
    cast(calendar_year * 10000 + month_number * 100 + 1 as {{ dbt.type_int() }}) as date_key,
    month_start_date,
    month_end_date,
    cast(extract(day from month_end_date) as {{ dbt.type_int() }})       as days_in_month,
    cast(calendar_year as {{ dbt.type_int() }})                           as calendar_year,
    cast(calendar_quarter as {{ dbt.type_int() }})                        as calendar_quarter,
    'Q' || cast(calendar_quarter as {{ dbt.type_string() }})             as quarter_label,
    cast(month_number as {{ dbt.type_int() }})                            as month_number,
    case cast(month_number as {{ dbt.type_int() }})
        when 1 then 'Jan' when 2 then 'Feb' when 3 then 'Mar' when 4 then 'Apr'
        when 5 then 'May' when 6 then 'Jun' when 7 then 'Jul' when 8 then 'Aug'
        when 9 then 'Sep' when 10 then 'Oct' when 11 then 'Nov' when 12 then 'Dec'
    end                                                                   as month_name,
    cast(calendar_year as {{ dbt.type_string() }}) || '-'
        || lpad(cast(month_number as {{ dbt.type_string() }}), 2, '0')  as year_month
from final
