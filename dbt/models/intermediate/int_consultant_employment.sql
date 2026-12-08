-- Employment span per consultant, derived from the title-history event log.
-- hire_date        = first 'Hire' event
-- termination_date = last 'Layoff' event (NULL while employed)
-- Limitation: a re-hire after a layoff is not modelled (none in the data);
-- the singular test assert_no_rehire_after_layoff guards this assumption.
select
    consultant_id,
    min(case when event_type = 'Hire'   then event_date end) as hire_date,
    max(case when event_type = 'Layoff' then event_date end) as termination_date
from {{ ref('stg_title_history') }}
group by consultant_id
