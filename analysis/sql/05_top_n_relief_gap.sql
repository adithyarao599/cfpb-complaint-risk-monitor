-- 05_top_n_relief_gap.sql
-- Pattern : top N per group with ROW_NUMBER.
-- Question: within each product, which three ranked companies (>= 100
--           complaints) give relief least often compared with the product
--           average, in the 12 mature months 2025-10 to 2026-09?
-- Why     : a review shortlist. ROW_NUMBER returns exactly three per
--           product even with ties (unlike DENSE_RANK in 03).
-- Caution : a low relief rate is a reason to look, not proof of poor
--           treatment; complaint types differ between companies.
-- Run     : against marts after `dbt build`.

with ranked as (

    select
        product_group,
        company_name,
        complaints,
        relief_rate,
        product_relief_rate,
        relief_rate_vs_product,
        row_number() over (
            partition by product_group
            order by relief_rate_vs_product, complaints desc
        ) as shortlist_position
    from marts.mart_company_scorecard
    where is_ranked

)

select *
from ranked
where shortlist_position <= 3
order by product_group, shortlist_position;
