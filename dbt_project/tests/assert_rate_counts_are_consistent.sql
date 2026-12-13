-- The count columns Power BI divides must nest: relief <= closed <= complaints
-- and timely <= complaints. A row breaking this would give a rate above 100%.
select 'mart_monthly_product' as model, month_start::text as row_id, product_group
from {{ ref('mart_monthly_product') }}
where relief_complaints > closed_complaints
   or closed_complaints > complaints
   or timely_complaints > complaints

union all

select 'mart_company_scorecard', company_key, product_group
from {{ ref('mart_company_scorecard') }}
where relief_complaints > closed_complaints
   or closed_complaints > complaints
   or untimely_complaints > complaints
