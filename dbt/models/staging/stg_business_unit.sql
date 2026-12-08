select
    cast(BUSINESSUNITID as {{ dbt.type_int() }})              as business_unit_id,
    BUSINESS_UNIT_NAME                                        as business_unit_name
from {{ source('raw', 'businessunit') }}
