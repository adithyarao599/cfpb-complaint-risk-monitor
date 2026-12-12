-- dim_product: one row per product + sub-product + issue combination seen
-- in the complaints. Sub-issue is left on the fact: it is often empty and
-- would multiply the rows here for little reporting value.

with combinations as (

    select distinct
        product,
        sub_product,
        issue,
        product_group,
        is_credit_reporting
    from {{ ref('stg_complaints') }}

)

select
    {{ surrogate_key(['product', 'sub_product', 'issue']) }} as product_key,
    product,
    -- Label gaps for report slicers; the key above still uses the raw null.
    coalesce(sub_product, 'Not provided')                   as sub_product,
    coalesce(issue, 'Not provided')                         as issue,
    product_group,
    is_credit_reporting
from combinations
