-- mart_state_rates: complaints per 100,000 residents by state.
-- Grain: one row per state code in dim_state.
-- Window: the latest 12 loaded months (2025-12-01 to 2026-11-30). Volume
-- does not depend on response maturity, so the newest months are fine here.
-- Population: Census Vintage 2025 estimate for 1 July 2025.

{% set window_end = var("load_end_date") %}

with window_complaints as (

    select
        fct.state_code,
        product.is_credit_reporting
    from {{ ref('fct_complaints') }} as fct
    inner join {{ ref('dim_product') }} as product
        on fct.product_key = product.product_key
    where fct.date_received
        between ('{{ window_end }}'::date - interval '12 months' + interval '1 day')::date
            and '{{ window_end }}'::date
      and fct.state_code is not null

),

by_state as (

    select
        state_code,
        count(*)                                          as complaints_12m,
        count(*) filter (where not is_credit_reporting)   as complaints_12m_ex_credit_reporting
    from window_complaints
    group by state_code

),

joined as (

    select
        state.state_code,
        state.state_name,
        state.state_type,
        state.has_population,
        state.population_2025,
        coalesce(by_state.complaints_12m, 0)                     as complaints_12m,
        coalesce(by_state.complaints_12m_ex_credit_reporting, 0) as complaints_12m_ex_credit_reporting
    from {{ ref('dim_state') }} as state
    left join by_state
        on state.state_code = by_state.state_code

),

rated as (

    select
        joined.*,
        case when has_population
            then 100000.0 * complaints_12m / population_2025 end                     as per_100k_raw,
        case when has_population
            then 100000.0 * complaints_12m_ex_credit_reporting / population_2025 end as per_100k_ex_cr_raw
    from joined

)

select
    state_code,
    state_name,
    state_type,
    population_2025,
    complaints_12m,
    complaints_12m_ex_credit_reporting,
    round(per_100k_raw, 1)       as complaints_per_100k,
    round(per_100k_ex_cr_raw, 1) as complaints_per_100k_ex_credit_reporting,
    -- Ranked only where a population exists (50 states, DC, Puerto Rico).
    case when has_population
        then rank() over (partition by has_population order by per_100k_raw desc) end
        as rank_per_100k,
    case when has_population
        then rank() over (partition by has_population order by per_100k_ex_cr_raw desc) end
        as rank_per_100k_ex_credit_reporting
from rated
