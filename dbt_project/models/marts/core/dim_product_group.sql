-- dim_product_group: one row per short product label (11 rows).
-- The risk marts share product_group as a column. Power BI needs one small
-- table holding each label once, so a single slicer can filter the trend,
-- scorecard and emerging-issue marts together.

select
    product_group,
    product              as cfpb_product,
    is_credit_reporting
from {{ ref('product_groups') }}
