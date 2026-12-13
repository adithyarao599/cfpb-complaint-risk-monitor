-- Complaints in the scorecard must add up to the fact table's count for the
-- same 12-month window, so no company or product is lost in the joins.
{% set window_end = var("response_maturity_cutoff") %}

with mart as (
    select sum(complaints) as mart_complaints
    from {{ ref('mart_company_scorecard') }}
),

fact as (
    select count(*) as fact_complaints
    from {{ ref('fct_complaints') }}
    where date_received
        between ('{{ window_end }}'::date - interval '12 months' + interval '1 day')::date
            and '{{ window_end }}'::date
)

select *
from mart
cross join fact
where mart.mart_complaints <> fact.fact_complaints
