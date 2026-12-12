-- Every received date must fall inside the slice we chose to load
-- (ADR-002) and never in the future. A date outside it means the fetch
-- window or the date parsing in stg_complaints is wrong.
select
    complaint_id,
    date_received
from {{ ref('stg_complaints') }}
where date_received < date '{{ var("load_start_date") }}'
   or date_received > date '{{ var("load_end_date") }}'
   or date_received > current_date
