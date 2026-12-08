select
    {{ dbt.hash('title_id') }}   as title_key,
    title_id,
    title_name,
    level_rank
from {{ ref('stg_title') }}
