select
    TITLEID                                                   as title_id,
    TITLE_NAME                                                as title_name,
    -- seniority rank from the 'T<n>' code: T1 = most junior, T6 = most senior
    cast({{ dbt.right("TITLEID", "length(TITLEID) - 1") }} as {{ dbt.type_int() }}) as level_rank
from {{ source('raw', 'title') }}
