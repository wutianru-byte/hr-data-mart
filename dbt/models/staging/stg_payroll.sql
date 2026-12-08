with src as (
    select
        cast(RECORDID as {{ dbt.type_int() }})                as record_id,
        cast(CONSULTANTID as {{ dbt.type_string() }})        as consultant_id,
        {{ dbt.safe_cast("PAYMENT_DATE", api.Column.translate_type("date")) }} as payment_date,
        cast(AMOUNT as {{ dbt.type_numeric() }})              as amount
    from {{ source('raw', 'payroll') }}
)
select
    record_id,
    consultant_id,
    payment_date,
    cast({{ dbt.date_trunc('month', 'payment_date') }} as date) as month_start_date,
    amount
from src
