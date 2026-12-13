-- 07_powerbi_checks.sql
-- Expected values for the Power BI measures in powerbi/measures.dax.
-- After building the report, the EVALUATE checks at the end of measures.dax
-- (or the matching cards and visuals) must show these same numbers. If they
-- differ, the measure or a relationship is wrong, not the data.
-- Default report period: 2026-01-01 to 2026-11-30 (the latest loaded month),
-- compared with 2025-01-01 to 2025-11-30.

-- P1: headline cards for the default period.
with periods as (
    select
        case when month_start between '2026-01-01' and '2026-11-01' then 'current'
             when month_start between '2025-01-01' and '2025-11-01' then 'last_year' end as period,
        complaints,
        is_credit_reporting
    from marts.mart_monthly_product
)
select
    sum(complaints) filter (where period = 'current')                               as complaints,
    sum(complaints) filter (where period = 'last_year')                             as complaints_ly,
    round(sum(complaints) filter (where period = 'current')::numeric
        / sum(complaints) filter (where period = 'last_year') - 1, 4)               as yoy_growth,
    round(sum(complaints) filter (where period = 'current' and not is_credit_reporting)::numeric
        / sum(complaints) filter (where period = 'last_year' and not is_credit_reporting) - 1, 4)
                                                                                    as yoy_growth_ex_credit_reporting,
    round(sum(complaints) filter (where period = 'current' and is_credit_reporting)::numeric
        / sum(complaints) filter (where period = 'current'), 4)                     as credit_reporting_share
from periods;

-- P2: timely and relief rates for the default period. Only mature months
-- count, so this is really 2026-01 to 2026-09.
select
    sum(timely_complaints)                                          as timely_complaints,
    sum(complaints)                                                 as complaints,
    round(sum(timely_complaints)::numeric / sum(complaints), 4)     as timely_rate,
    round(sum(relief_complaints)::numeric / sum(closed_complaints), 4) as relief_rate
from marts.mart_monthly_product
where month_start between '2026-01-01' and '2026-11-01'
  and is_response_mature;

-- P3: the same per product group (YoY bar chart and tooltips).
select
    product_group,
    sum(complaints) filter (where month_start >= '2026-01-01')     as complaints,
    round(sum(complaints) filter (where month_start >= '2026-01-01')::numeric
        / nullif(sum(complaints) filter (where month_start between '2025-01-01' and '2025-11-01'), 0) - 1, 4)
                                                                    as yoy_growth,
    round(sum(timely_complaints) filter (where month_start >= '2026-01-01' and is_response_mature)::numeric
        / nullif(sum(complaints) filter (where month_start >= '2026-01-01' and is_response_mature), 0), 4)
                                                                    as timely_rate,
    round(sum(relief_complaints) filter (where month_start >= '2026-01-01' and is_response_mature)::numeric
        / nullif(sum(closed_complaints) filter (where month_start >= '2026-01-01' and is_response_mature), 0), 4)
                                                                    as relief_rate
from marts.mart_monthly_product
where month_start between '2025-01-01' and '2026-11-01'
group by product_group
order by yoy_growth desc;

-- P4: scorecard page with Student loan selected, ranked companies only.
select
    company_name,
    complaints,
    round(1 - untimely_complaints::numeric / complaints, 4)              as timely_rate,
    round(relief_complaints::numeric / nullif(closed_complaints, 0), 4)  as relief_rate,
    product_relief_rate,
    relief_rate_vs_product
from marts.mart_company_scorecard
where product_group = 'Student loan'
  and is_ranked
order by complaints desc;

-- P5: early-warning card.
select count(*) as flagged_issues_latest_month
from marts.mart_emerging_issues
where is_emerging and is_latest_month;

-- P6: state rates, top 5 without credit reporting, plus the all-area rate.
select state_code, complaints_per_100k_ex_credit_reporting, complaints_per_100k
from marts.mart_state_rates
where rank_per_100k_ex_credit_reporting <= 5
order by rank_per_100k_ex_credit_reporting;

select
    round(sum(complaints_12m_ex_credit_reporting)::numeric / sum(population_2025) * 100000, 1)
        as per_100k_ex_credit_reporting_all_areas
from marts.mart_state_rates
where population_2025 is not null;

-- P7: scorecard page with Bank account selected. Product relief must be the
-- same on every row (0.1836); a gap of 0 everywhere means the benchmark
-- measure is returning each company's own rate.
select company_name, complaints, relief_rate, product_relief_rate, relief_rate_vs_product
from marts.mart_company_scorecard
where product_group = 'Bank account' and is_ranked
order by complaints desc
limit 4;

-- P8: scorecard page as captured in docs/screenshots/02_companies.png
-- (Prepaid card selected): ranked companies, benchmark, and the late-response
-- bars, whose 5th place is a three-way tie at 5.
select company_name, complaints,
       round(1 - untimely_complaints::numeric / complaints, 4)              as timely_rate,
       round(relief_complaints::numeric / nullif(closed_complaints, 0), 4)  as relief_rate,
       product_relief_rate,
       relief_rate_vs_product
from marts.mart_company_scorecard
where product_group = 'Prepaid card' and is_ranked
order by complaints desc;

select company_name, untimely_complaints
from marts.mart_company_scorecard
where product_group = 'Prepaid card'
order by untimely_complaints desc, company_name
limit 7;
