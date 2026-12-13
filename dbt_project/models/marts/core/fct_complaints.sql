-- fct_complaints: the fact table of the star schema.
-- Grain: one row per complaint (complaint_id). Descriptive attributes live
-- in the dimensions; this table holds keys, dates, outcomes and flags.

with complaints as (

    select * from {{ ref('stg_complaints') }}

)

select
    complaint_id,

    -- Keys to the dimensions. Built with the same macro and the same
    -- columns as dim_company / dim_product, so they always match.
    {{ surrogate_key(['company_name']) }}                   as company_key,
    {{ surrogate_key(['product', 'sub_product', 'issue']) }} as product_key,
    state_code,                                              -- dim_state
    date_received,                                           -- dim_date

    date_trunc('month', date_received)::date                as month_start,
    date_sent_to_company,
    date_sent_to_company - date_received                    as days_to_send,

    -- Attributes kept on the fact because they describe this one complaint
    -- (no dimension would be smaller than the fact itself).
    sub_issue,
    zip_code,
    tags,
    submitted_via,
    company_response,
    company_public_response,

    -- Outcome flags. is_relief / is_monetary_relief are null while the
    -- outcome is unknown, so avg(flag::int) ignores open complaints.
    is_timely,
    is_relief,
    case
        when is_relief is null then null
        else company_response = 'Closed with monetary relief'
    end                                                      as is_monetary_relief,
    coalesce(company_response = 'In progress', false)        as is_in_progress,

    -- True when enough time has passed for the response to be settled.
    date_received <= '{{ var("response_maturity_cutoff") }}'::date as is_response_mature

from complaints
