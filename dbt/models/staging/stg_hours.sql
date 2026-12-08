-- Hours entries. A consultant can have several entries in one month.
with src as (
    select
        cast(CONSULTANTID as {{ dbt.type_string() }})        as consultant_id,
        {{ dbt.safe_cast("DATE", api.Column.translate_type("date")) }} as entry_date,
        cast(BILLABLE_HOURS as {{ dbt.type_numeric() }})          as billable_hours,
        cast(TABLE_NONBILLABLEHOURS as {{ dbt.type_numeric() }})  as non_billable_hours
    from {{ source('raw', 'non_billable_hours') }}
)
select
    consultant_id,
    entry_date,
    cast({{ dbt.date_trunc('month', 'entry_date') }} as date) as month_start_date,
    billable_hours,
    non_billable_hours
from src
