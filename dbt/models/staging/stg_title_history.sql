-- Title / salary event log. Dates arrive as TEXT and are parsed here once.
select
    cast(RECORDID as {{ dbt.type_int() }})                    as record_id,
    cast(CONSULTANTID as {{ dbt.type_string() }})            as consultant_id,
    TITLEID                                                   as title_id,
    {{ dbt.safe_cast("START_DATE", api.Column.translate_type("date")) }} as event_date,
    EVENT_TYPE                                                as event_type,
    cast(SALARY as {{ dbt.type_numeric() }})                  as annual_salary
from {{ source('raw', 'consultanttitlehistory') }}
