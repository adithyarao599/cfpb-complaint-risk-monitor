-- State complaints must add up to the fact table's complaints with a state
-- in the same window; otherwise a state code is missing from dim_state.
{% set window_end = var("load_end_date") %}

with mart as (
    select sum(complaints_12m) as mart_complaints
    from {{ ref('mart_state_rates') }}
),

fact as (
    select count(*) as fact_complaints
    from {{ ref('fct_complaints') }}
    where state_code is not null
      and date_received
        between ('{{ window_end }}'::date - interval '12 months' + interval '1 day')::date
            and '{{ window_end }}'::date
)

select *
from mart
cross join fact
where mart.mart_complaints <> fact.fact_complaints
