-- 06_insights.sql
-- Purpose : the queries behind every number in INSIGHTS.md. Each block is
--           labelled with the finding it supports (F1-F5).
-- Run     : against marts after `dbt build`.

-- F1a. Credit reporting share of complaints by year received.
select
    extract(year from month_start)::int                          as year,
    sum(complaints)                                              as complaints,
    round(sum(complaints) filter (where is_credit_reporting)::numeric
          / sum(complaints), 4)                                  as credit_reporting_share
from marts.mart_monthly_product
group by 1
order by 1;

-- F1b. Concentration: see 04_company_concentration_running_total.sql.

-- F1c. Growth Jan-Nov 2026 vs Jan-Nov 2025, by product group.
select
    product_group,
    sum(complaints) filter (where month_start between '2025-01-01' and '2025-11-01') as jan_nov_2025,
    sum(complaints) filter (where month_start between '2026-01-01' and '2026-11-01') as jan_nov_2026,
    round(sum(complaints) filter (where month_start between '2026-01-01' and '2026-11-01')::numeric
          / sum(complaints) filter (where month_start between '2025-01-01' and '2025-11-01') - 1, 4) as growth
from marts.mart_monthly_product
group by product_group
order by growth desc;

-- F1d. Total growth Jan-Nov 2026 vs Jan-Nov 2025, with and without credit
--      reporting, and without both credit reporting and money transfer
--      (whose 2025 base is inflated by the January 2025 surge, see F2).
select
    segment,
    sum(complaints) filter (where month_start between '2025-01-01' and '2025-11-01') as jan_nov_2025,
    sum(complaints) filter (where month_start between '2026-01-01' and '2026-11-01') as jan_nov_2026,
    round(sum(complaints) filter (where month_start between '2026-01-01' and '2026-11-01')::numeric
          / sum(complaints) filter (where month_start between '2025-01-01' and '2025-11-01') - 1, 4) as growth
from (
    select 'All products' as segment, month_start, complaints
    from marts.mart_monthly_product
    union all
    select 'Excluding credit reporting', month_start, complaints
    from marts.mart_monthly_product where not is_credit_reporting
    union all
    select 'Excluding credit reporting and money transfer', month_start, complaints
    from marts.mart_monthly_product where not is_credit_reporting and product_group <> 'Money transfer'
) as segments
group by segment
order by segment;

-- F2a. Money transfer complaints per month around January 2025, and the
--      two companies behind the surge.
select
    fct.month_start,
    count(*)                                                        as money_transfer_complaints,
    count(*) filter (where company.company_name = 'Block, Inc.')    as block_inc,
    count(*) filter (where company.company_name = 'Early Warning Services, LLC') as early_warning_services
from marts.fct_complaints as fct
inner join marts.dim_product as product on fct.product_key = product.product_key
inner join marts.dim_company as company on fct.company_key = company.company_key
where product.product_group = 'Money transfer'
  and fct.month_start between date '2024-10-01' and date '2025-04-01'
group by fct.month_start
order by fct.month_start;

-- F2b. Product groups' change from December 2024 to January 2025.
select product_group, prev_month_complaints as dec_2024, complaints as jan_2025, mom_growth
from marts.mart_monthly_product
where month_start = date '2025-01-01'
order by mom_growth desc;

-- F3a. Timely rate by product, scorecard window 2025-10 to 2026-09.
select distinct product_group, product_timely_rate
from marts.mart_company_scorecard
order by product_timely_rate;

-- F3b. Student loan: which companies the late responses come from.
select
    company_name,
    complaints,
    untimely_complaints,
    timely_rate,
    round(untimely_complaints::numeric
          / sum(untimely_complaints) over (), 4) as share_of_product_untimely
from marts.mart_company_scorecard
where product_group = 'Student loan'
order by untimely_complaints desc
limit 5;

-- F4a. Credit card relief rate, 2024 vs the 12 mature months 2025-10..2026-09.
select
    case when date_received <= date '2024-12-31' then '2024' else '2025-10 to 2026-09' end as period,
    count(*)                       as closed_complaints,
    round(avg(is_relief::int), 4)  as relief_rate
from marts.fct_complaints as fct
inner join marts.dim_product as product on fct.product_key = product.product_key
where product.product_group = 'Credit card'
  and fct.is_relief is not null
  and (fct.date_received between date '2024-01-01' and date '2024-12-31'
       or fct.date_received between date '2025-10-01' and date '2026-09-30')
group by 1
order by 1;

-- F4b. Same comparison within the eight largest issuers (by recent closed
--      complaints), to check the fall is not just a change in company mix.
with closed as (
    select
        company.company_name,
        fct.date_received <= date '2024-12-31' as is_2024,
        fct.is_relief
    from marts.fct_complaints as fct
    inner join marts.dim_product as product on fct.product_key = product.product_key
    inner join marts.dim_company as company on fct.company_key = company.company_key
    where product.product_group = 'Credit card'
      and fct.is_relief is not null
      and (fct.date_received between date '2024-01-01' and date '2024-12-31'
           or fct.date_received between date '2025-10-01' and date '2026-09-30')
)

select
    company_name,
    count(*) filter (where is_2024)                        as closed_2024,
    round(avg(is_relief::int) filter (where is_2024), 4)   as relief_rate_2024,
    count(*) filter (where not is_2024)                    as closed_recent,
    round(avg(is_relief::int) filter (where not is_2024), 4) as relief_rate_recent
from closed
group by company_name
order by closed_recent desc
limit 8;
