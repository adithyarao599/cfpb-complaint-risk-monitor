-- Each month's complaints summed over product groups in the mart must equal
-- the fact table's count for that month: no complaint lost or counted twice.
with mart as (
    select month_start, sum(complaints) as mart_complaints
    from {{ ref('mart_monthly_product') }}
    group by month_start
),

fact as (
    select month_start, count(*) as fact_complaints
    from {{ ref('fct_complaints') }}
    group by month_start
)

select
    coalesce(mart.month_start, fact.month_start) as month_start,
    mart.mart_complaints,
    fact.fact_complaints
from mart
full outer join fact
    on mart.month_start = fact.month_start
where mart.mart_complaints is distinct from fact.fact_complaints
