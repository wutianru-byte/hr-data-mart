-- Business units are the firm's geographic regions.
select
    {{ dbt.hash('business_unit_id') }}  as business_unit_key,
    business_unit_id,
    business_unit_name
from {{ ref('stg_business_unit') }}
