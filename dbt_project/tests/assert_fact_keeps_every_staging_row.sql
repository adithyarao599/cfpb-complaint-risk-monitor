-- The fact table has the same grain as staging (one row per complaint), so
-- the row counts must be equal.
with counts as (
    select
        (select count(*) from {{ ref('stg_complaints') }}) as staging_rows,
        (select count(*) from {{ ref('fct_complaints') }}) as fact_rows
)

select *
from counts
where staging_rows <> fact_rows
