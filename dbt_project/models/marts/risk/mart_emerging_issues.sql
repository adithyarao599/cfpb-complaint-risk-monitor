-- mart_emerging_issues: which issues jumped unusually in a month?
-- Grain: one row per month, product group and issue (zero-filled).
-- Each month is compared with the 12 months BEFORE it (the current month is
-- left out, so a spike cannot inflate its own baseline):
--     z_score = (complaints - trailing mean) / trailing standard deviation
-- Flagged when z >= var emerging_z_threshold (2), complaints >= var
-- emerging_min_complaints (50) and the issue had complaints in each of the
-- 12 previous months. See ADR-014 for why, and for the limits of this method.

with complaints as (

    select
        fct.month_start,
        product.product_group,
        product.issue
    from {{ ref('fct_complaints') }} as fct
    inner join {{ ref('dim_product') }} as product
        on fct.product_key = product.product_key

),

months as (

    select distinct month_start
    from {{ ref('dim_date') }}
    where date_day between '{{ var("load_start_date") }}' and '{{ var("load_end_date") }}'

),

issues as (

    select distinct product_group, issue
    from {{ ref('dim_product') }}

),

grid as (

    select months.month_start, issues.product_group, issues.issue
    from months
    cross join issues

),

monthly as (

    select month_start, product_group, issue, count(*) as complaints
    from complaints
    group by month_start, product_group, issue

),

filled as (

    select
        grid.month_start,
        grid.product_group,
        grid.issue,
        coalesce(monthly.complaints, 0) as complaints
    from grid
    left join monthly
        on grid.month_start = monthly.month_start
        and grid.product_group = monthly.product_group
        and grid.issue = monthly.issue

),

with_baseline as (

    select
        filled.*,
        avg(complaints)         over trailing_12 as trailing_12m_mean,
        stddev_samp(complaints) over trailing_12 as trailing_12m_sd,
        count(*)                over trailing_12 as trailing_months,
        count(*) filter (where complaints > 0) over trailing_12 as trailing_months_with_complaints
    from filled
    window trailing_12 as (
        partition by product_group, issue
        order by month_start
        rows between 12 preceding and 1 preceding
    )

),

scored as (

    select
        with_baseline.*,
        -- Established = a full year of history with complaints every month.
        -- New or sporadic issues have a baseline of mostly zeros, which
        -- would make almost any count look like a huge spike.
        trailing_months = 12 and trailing_months_with_complaints = 12 as is_established,
        case
            when trailing_months = 12 and trailing_12m_sd > 0
                then (complaints - trailing_12m_mean) / trailing_12m_sd
        end as z_score_raw
    from with_baseline

)

select
    month_start,
    product_group,
    issue,
    complaints,
    round(trailing_12m_mean, 1)   as trailing_12m_mean,
    round(trailing_12m_sd, 1)     as trailing_12m_sd,
    is_established,
    round(z_score_raw, 2)         as z_score,
    coalesce(
        is_established
        and z_score_raw >= {{ var("emerging_z_threshold") }}
        and complaints >= {{ var("emerging_min_complaints") }},
        false
    )                             as is_emerging,
    month_start = max(month_start) over () as is_latest_month
from scored
