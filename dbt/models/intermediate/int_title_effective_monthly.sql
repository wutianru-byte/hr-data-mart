-- Title and annual salary in effect for each consultant-month.
--
-- Definition: the latest title-history event dated ON OR BEFORE THE LAST DAY of
-- the month. (The original course model used the FIRST day of the month, which
-- left mid-month hires without a title in their first month and delayed
-- mid-month promotions by one month.)
select
    cm.consultant_id,
    cm.month_start_date,
    th.title_id,
    th.annual_salary
from {{ ref('int_consultant_months') }} cm
join {{ ref('stg_title_history') }} th
  on th.consultant_id = cm.consultant_id
 and th.event_date <= cm.month_end_date
qualify row_number() over (
    partition by cm.consultant_id, cm.month_start_date
    order by th.event_date desc, th.record_id desc
) = 1
