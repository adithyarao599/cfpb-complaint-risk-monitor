-- is_relief must be null exactly when the outcome is unknown
-- ('In progress' or missing) and set for every closed complaint.
select
    complaint_id,
    company_response,
    is_relief
from {{ ref('stg_complaints') }}
where (is_relief is null) <> (company_response is null or company_response = 'In progress')
