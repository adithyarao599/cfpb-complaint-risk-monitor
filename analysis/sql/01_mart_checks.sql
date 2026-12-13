-- 01_mart_checks.sql
-- Purpose : sanity checks on the Session 4 marts, and the source of the
--           mart-related numbers quoted in README.md and DECISIONS.md.
-- Run     : after `.\scripts\dbt.ps1 build`, against the marts schema.
-- Author  : built with Claude Code, 2026-12-13.

-- 1. Monthly product mart: hand-checkable LAG, rolling average and YoY
--    values for one product (compare mom_growth with (5182-5247)/5247).
select
    month_start,
    complaints,
    prev_month_complaints,
    same_month_last_year_complaints,
    mom_growth,
    yoy_growth,
    rolling_3m_avg,
    timely_rate,
    relief_rate
from marts.mart_monthly_product
where product_group = 'Credit card'
  and month_start in ('2024-01-01', '2024-02-01', '2024-03-01', '2025-03-01',
                      '2026-09-01', '2026-10-01', '2026-11-01')
order by month_start;

-- 2. Scorecard coverage: how many companies per product reach the
--    100-complaint minimum, and what share of volume they cover.
select
    product_group,
    count(*)                                   as companies,
    count(*) filter (where is_ranked)          as ranked_companies,
    round(sum(complaints) filter (where is_ranked)::numeric
          / sum(complaints), 3)                as share_of_volume_ranked
from marts.mart_company_scorecard
group by product_group
order by companies desc;

-- 3. Emerging issues: flagged vs established issues per month. Bursts
--    (e.g. January 2025) show market-wide surges, not issue-specific ones.
select
    month_start,
    count(*) filter (where is_emerging)    as flagged_issues,
    count(*) filter (where is_established) as established_issues
from marts.mart_emerging_issues
where month_start >= '2025-01-01'
group by month_start
order by month_start;

-- 4. State rates: top 5 and bottom 3 by complaints per 100k, with the
--    rate excluding credit reporting alongside.
select
    state_code,
    complaints_12m,
    complaints_per_100k,
    rank_per_100k,
    complaints_per_100k_ex_credit_reporting,
    rank_per_100k_ex_credit_reporting
from marts.mart_state_rates
where rank_per_100k <= 5 or rank_per_100k >= 50
order by rank_per_100k;

-- 5. Product relief benchmarks in the scorecard window (ADR-013).
select distinct
    product_group,
    product_relief_rate,
    product_timely_rate
from marts.mart_company_scorecard
order by product_relief_rate;

-- 6. Issue history used to set the emerging-issue guards (ADR-014):
--    how many product/issue pairs first appeared after January 2024, and
--    the distribution of pair counts in the latest month.
with first_seen as (
    select product_group, issue, min(month_start) as first_month
    from marts.mart_emerging_issues
    where complaints > 0
    group by product_group, issue
)

select
    count(*)                                              as product_issue_pairs,
    count(*) filter (where first_month > date '2024-01-01') as first_seen_after_jan_2024
from first_seen;

select
    percentile_cont(0.5) within group (order by complaints) as median_pair_complaints,
    count(*)                                                as pairs_with_complaints,
    count(*) filter (where complaints >= 50)                as pairs_at_or_above_floor
from marts.mart_emerging_issues
where is_latest_month
  and complaints > 0;
