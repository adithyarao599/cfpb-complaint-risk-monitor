-- Staging must neither drop nor duplicate rows: it only cleans columns.
-- A mismatch would usually come from a join fanning out (for example a
-- duplicate product in the product_groups seed).
with counts as (
    select
        (select count(*) from {{ source('raw', 'complaints') }}) as raw_rows,
        (select count(*) from {{ ref('stg_complaints') }})       as staging_rows
)

select *
from counts
where raw_rows <> staging_rows
