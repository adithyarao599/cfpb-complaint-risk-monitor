-- mart_company_scorecard: how each company handles complaints, compared
-- with other companies in the same product group.
-- Grain: one row per company and product group.
-- Window: the 12 months ending at the response maturity cutoff
-- (2025-10-01 to 2026-09-30), so newer, still-open complaints do not drag
-- relief rates down. Rates are fractions (0.25 = 25%).

{% set window_end = var("response_maturity_cutoff") %}

with window_complaints as (

    select
        fct.company_key,
        product.product_group,
        fct.is_timely,
        fct.is_relief,
        fct.is_monetary_relief
    from {{ ref('fct_complaints') }} as fct
    inner join {{ ref('dim_product') }} as product
        on fct.product_key = product.product_key
    where fct.date_received
        between ('{{ window_end }}'::date - interval '12 months' + interval '1 day')::date
            and '{{ window_end }}'::date

),

company_product as (

    select
        company_key,
        product_group,
        count(*)                                      as complaints,
        count(*) filter (where not is_timely)         as untimely_complaints,
        count(*) filter (where is_relief is not null) as closed_complaints,
        count(*) filter (where is_relief)             as relief_complaints,
        -- avg() of a 0/1 value is the share of 1s; nulls (open complaints)
        -- are skipped automatically.
        avg(is_timely::int)                           as timely_rate,
        avg(is_relief::int)                           as relief_rate,
        avg(is_monetary_relief::int)                  as monetary_relief_rate
    from window_complaints
    group by company_key, product_group

),

-- The product group's overall rates, weighting every complaint equally.
product_benchmark as (

    select
        product_group,
        avg(is_timely::int)  as product_timely_rate,
        avg(is_relief::int)  as product_relief_rate
    from window_complaints
    group by product_group

),

scored as (

    select
        company_product.*,
        company_product.complaints >= {{ var("scorecard_min_complaints") }} as is_ranked,
        product_benchmark.product_timely_rate,
        product_benchmark.product_relief_rate,
        company_product.complaints::numeric
            / sum(company_product.complaints) over (partition by company_product.product_group)
            as share_of_product_complaints
    from company_product
    inner join product_benchmark
        on company_product.product_group = product_benchmark.product_group

),

ranked as (

    select
        scored.*,
        -- Partitioning by is_ranked as well means eligible companies are
        -- ranked only against each other; small ones get null below.
        rank() over eligible_by_volume              as volume_rank_raw,
        count(*) over (partition by product_group, is_ranked) as ranked_companies_raw,
        -- percent_rank: 0 = lowest rate in the product, 1 = highest.
        percent_rank() over eligible_by_relief      as relief_rate_percentile_raw,
        percent_rank() over eligible_by_timely      as timely_rate_percentile_raw
    from scored
    window
        eligible_by_volume as (partition by product_group, is_ranked order by complaints desc),
        eligible_by_relief as (partition by product_group, is_ranked order by relief_rate),
        eligible_by_timely as (partition by product_group, is_ranked order by timely_rate)

)

select
    ranked.company_key,
    company.company_name,
    ranked.product_group,
    ranked.complaints,
    ranked.closed_complaints,
    ranked.untimely_complaints,
    ranked.relief_complaints,
    round(ranked.share_of_product_complaints, 4)                   as share_of_product_complaints,
    round(ranked.timely_rate, 4)                                   as timely_rate,
    round(ranked.relief_rate, 4)                                   as relief_rate,
    round(ranked.monetary_relief_rate, 4)                          as monetary_relief_rate,
    round(ranked.product_timely_rate, 4)                           as product_timely_rate,
    round(ranked.product_relief_rate, 4)                           as product_relief_rate,
    round(ranked.relief_rate - ranked.product_relief_rate, 4)      as relief_rate_vs_product,
    ranked.is_ranked,
    case when ranked.is_ranked then ranked.ranked_companies_raw end         as ranked_companies_in_product,
    case when ranked.is_ranked then ranked.volume_rank_raw end              as volume_rank_in_product,
    case when ranked.is_ranked then round(ranked.relief_rate_percentile_raw::numeric, 4) end as relief_rate_percentile,
    case when ranked.is_ranked then round(ranked.timely_rate_percentile_raw::numeric, 4) end as timely_rate_percentile
from ranked
inner join {{ ref('dim_company') }} as company
    on ranked.company_key = company.company_key
