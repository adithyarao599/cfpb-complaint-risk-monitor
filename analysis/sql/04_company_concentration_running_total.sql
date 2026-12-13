-- 04_company_concentration_running_total.sql
-- Pattern : running total (cumulative sum over an ordered window).
-- Question: how concentrated are complaints across companies, with and
--           without credit reporting? How many companies make up 50% and
--           80% of complaints in the latest 12 months (2025-12 to 2026-11)?
-- Why     : a risk team with limited reviewers wants to know whether a few
--           companies explain most of the volume (a Pareto view).
-- Run     : against marts after `dbt build`.

with company_volume as (

    select
        product.is_credit_reporting,
        fct.company_key,
        count(*) as complaints
    from marts.fct_complaints as fct
    inner join marts.dim_product as product
        on fct.product_key = product.product_key
    where fct.date_received between date '2025-12-01' and date '2026-11-30'
    group by product.is_credit_reporting, fct.company_key

),

cumulative as (

    select
        is_credit_reporting,
        company_key,
        complaints,
        row_number() over by_volume                                  as company_rank,
        sum(complaints) over (by_volume rows between unbounded preceding and current row)
            ::numeric / sum(complaints) over (partition by is_credit_reporting) as cumulative_share
    from company_volume
    window by_volume as (partition by is_credit_reporting order by complaints desc, company_key)

)

select
    case when is_credit_reporting then 'Credit reporting' else 'All other products' end as segment,
    count(*)                                                    as companies,
    min(company_rank) filter (where cumulative_share >= 0.5)    as companies_for_50_pct,
    min(company_rank) filter (where cumulative_share >= 0.8)    as companies_for_80_pct,
    round(max(cumulative_share) filter (where company_rank = 10), 4) as top_10_share
from cumulative
group by is_credit_reporting
order by is_credit_reporting;
