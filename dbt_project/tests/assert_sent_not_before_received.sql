-- A complaint cannot be forwarded to the company before the CFPB received it.
-- Returns the offending complaints; the test passes when none come back.
select
    complaint_id,
    date_received,
    date_sent_to_company
from {{ ref('stg_complaints') }}
where date_sent_to_company < date_received
