-- One row per consultant. Contact details other than email are dropped.
select
    cast(CONSULTANTID as {{ dbt.type_string() }})            as consultant_id,
    cast(BUSINESSUNITID as {{ dbt.type_int() }})              as business_unit_id,
    trim(FIRST_NAME)                                          as first_name,
    trim(LAST_NAME)                                           as last_name,
    lower(trim(EMAIL))                                        as email,
    cast(HIRE_YEAR as {{ dbt.type_int() }})                   as hire_year,
    {{ dbt.safe_cast("LAST_UPDATE", api.Column.translate_type("timestamp")) }} as last_updated_at
from {{ source('raw', 'consultant') }}
