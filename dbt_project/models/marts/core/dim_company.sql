-- dim_company: one row per company name the CFPB uses.
-- The CFPB publishes no company ID, so the key is a hash of the name.
-- Different legal entities of one group (for example two bank subsidiaries)
-- stay separate rows, exactly as the CFPB lists them.

with complaints as (

    select company_name, date_received
    from {{ ref('stg_complaints') }}

)

select
    {{ surrogate_key(['company_name']) }}   as company_key,
    company_name,
    min(date_received)                      as first_complaint_date,
    max(date_received)                      as last_complaint_date
from complaints
group by company_name
