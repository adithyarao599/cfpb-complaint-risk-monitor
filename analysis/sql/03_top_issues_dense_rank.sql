-- 03_top_issues_dense_rank.sql
-- Pattern : DENSE_RANK (top N per group, ties share a rank).
-- Question: what are the three most common issues in each product group
--           over the latest 12 months (2025-12 to 2026-11)?
-- Why     : DENSE_RANK gives tied issues the same rank without skipping
--           the next number (1, 1, 2), so "top 3" can return more than three
--           rows when there are ties, and never silently drops a tied issue.
-- Run     : against marts after `dbt build`.

with issue_totals as (

    select
        product_group,
        issue,
        sum(complaints) as complaints_12m
    from marts.mart_emerging_issues
    where month_start between date '2025-12-01' and date '2026-11-01'
    group by product_group, issue

),

ranked as (

    select
        product_group,
        issue,
        complaints_12m,
        round(complaints_12m::numeric
              / sum(complaints_12m) over (partition by product_group), 4) as share_of_product,
        dense_rank() over (
            partition by product_group
            order by complaints_12m desc
        ) as issue_rank
    from issue_totals
    where complaints_12m > 0

)

select *
from ranked
where issue_rank <= 3
order by product_group, issue_rank;
