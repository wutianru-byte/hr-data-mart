-- The model assumes a consultant is not re-hired after a layoff.
-- Fails if a 'Hire' or 'Promotion' event is dated after that consultant's layoff.
with layoffs as (
    select consultant_id, max(event_date) as layoff_date
    from {{ ref('stg_title_history') }}
    where event_type = 'Layoff'
    group by 1
)
select th.consultant_id, th.event_type, th.event_date, l.layoff_date
from {{ ref('stg_title_history') }} th
join layoffs l on l.consultant_id = th.consultant_id
where th.event_type in ('Hire', 'Promotion') and th.event_date > l.layoff_date
