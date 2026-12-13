-- mart_monthly_product: complaint trends by product group.
-- Grain: one row per month and product group, including months with zero
-- complaints, so LAG(1) is always "last month" and LAG(12) "a year ago".
-- All rates and changes are fractions: 0.25 means 25%.

with complaints as (

    select
        fct.month_start,
        product.product_group,
        fct.is_timely,
        fct.is_relief
    from {{ ref('fct_complaints') }} as fct
    inner join {{ ref('dim_product') }} as product
        on fct.product_key = product.product_key

),

months as (

    select distinct month_start
    from {{ ref('dim_date') }}
    where date_day between '{{ var("load_start_date") }}' and '{{ var("load_end_date") }}'

),

product_groups as (

    select distinct product_group, is_credit_reporting
    from {{ ref('dim_product') }}

),

-- Every month x every product group, so a month with no complaints
-- still appears (with 0) instead of silently shifting the LAG.
grid as (

    select months.month_start, product_groups.product_group, product_groups.is_credit_reporting
    from months
    cross join product_groups

),

monthly as (

    select
        month_start,
        product_group,
        count(*)                                     as complaints,
        count(*) filter (where is_timely)            as timely_complaints,
        count(*) filter (where is_relief is not null) as closed_complaints,
        count(*) filter (where is_relief)            as relief_complaints
    from complaints
    group by month_start, product_group

),

filled as (

    select
        grid.month_start,
        grid.product_group,
        grid.is_credit_reporting,
        coalesce(monthly.complaints, 0)        as complaints,
        coalesce(monthly.timely_complaints, 0) as timely_complaints,
        coalesce(monthly.closed_complaints, 0) as closed_complaints,
        coalesce(monthly.relief_complaints, 0) as relief_complaints,
        -- A month is mature when its last day is on or before the cutoff.
        (grid.month_start + interval '1 month' - interval '1 day')::date
            <= '{{ var("response_maturity_cutoff") }}'::date as is_response_mature
    from grid
    left join monthly
        on grid.month_start = monthly.month_start
        and grid.product_group = monthly.product_group

),

with_windows as (

    select
        filled.*,
        lag(complaints, 1)  over by_product                  as prev_month_complaints,
        lag(complaints, 12) over by_product                  as same_month_last_year_complaints,
        avg(complaints) over (by_product rows between 2 preceding and current row) as rolling_3m_avg_raw,
        row_number() over by_product                         as month_number,
        sum(complaints) over (partition by month_start)      as month_total_complaints,
        sum(complaints) filter (where not is_credit_reporting)
            over (partition by month_start)                  as month_total_ex_credit_reporting
    from filled
    window by_product as (partition by product_group order by month_start)

)

select
    month_start,
    product_group,
    is_credit_reporting,
    complaints,
    -- Counts behind the rates, so Power BI can add them up across months
    -- and products and divide once, instead of averaging rates.
    timely_complaints,
    closed_complaints,
    relief_complaints,
    prev_month_complaints,
    same_month_last_year_complaints,
    round((complaints - prev_month_complaints)::numeric
        / nullif(prev_month_complaints, 0), 4)              as mom_growth,
    round((complaints - same_month_last_year_complaints)::numeric
        / nullif(same_month_last_year_complaints, 0), 4)    as yoy_growth,
    -- Only shown once three months exist, so the first two months are not
    -- averages of fewer months pretending to be 3-month averages.
    case when month_number >= 3 then round(rolling_3m_avg_raw, 1) end as rolling_3m_avg,
    round(complaints::numeric / nullif(month_total_complaints, 0), 4) as share_of_month,
    case
        when not is_credit_reporting
            then round(complaints::numeric / nullif(month_total_ex_credit_reporting, 0), 4)
    end                                                     as share_of_month_ex_credit_reporting,
    is_response_mature,
    -- Response quality only for mature months; null otherwise.
    case when is_response_mature
        then round(timely_complaints::numeric / nullif(complaints, 0), 4) end as timely_rate,
    case when is_response_mature
        then round(relief_complaints::numeric / nullif(closed_complaints, 0), 4) end as relief_rate
from with_windows
