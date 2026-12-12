-- stg_complaints: one row per complaint, cleaned and typed.
-- Only cleaning happens here: renaming, typing, turning 'None' into null,
-- fixing state codes, and two simple flags. Metrics belong in the marts.

with source as (

    select * from {{ source('raw', 'complaints') }}

),

product_groups as (

    select * from {{ ref('product_groups') }}

),

cleaned as (

    select
        complaint_id::bigint                                   as complaint_id,

        -- The API returns timestamps; the first 10 characters are the
        -- received date the API itself filters on (checked on every row).
        left(date_received, 10)::date                          as date_received,
        left({{ clean_text('date_sent_to_company') }}, 10)::date as date_sent_to_company,

        {{ clean_text('product') }}                            as product,
        {{ clean_text('sub_product') }}                        as sub_product,
        {{ clean_text('issue') }}                              as issue,
        {{ clean_text('sub_issue') }}                          as sub_issue,
        {{ clean_text('company') }}                            as company_name,

        -- One source row spells out a territory instead of using its code.
        case
            when upper(trim(state)) = 'UNITED STATES MINOR OUTLYING ISLANDS' then 'UM'
            else upper({{ clean_text('state') }})
        end                                                    as state_code,

        -- Kept as text: ZIP codes are masked to 3 digits + XX (or XXXXX)
        -- and leading zeros matter.
        {{ clean_text('zip_code') }}                           as zip_code,
        {{ clean_text('tags') }}                               as tags,
        {{ clean_text('submitted_via') }}                      as submitted_via,
        {{ clean_text('company_response') }}                   as company_response,
        {{ clean_text('company_public_response') }}            as company_public_response,

        case {{ clean_text('timely_response') }}
            when 'Yes' then true
            when 'No' then false
        end                                                    as is_timely

    from source

),

final as (

    select
        cleaned.*,

        -- Did the consumer get something back? Null when the outcome is not
        -- known yet ('In progress') or missing, so rates can exclude those.
        case
            when cleaned.company_response in (
                'Closed with monetary relief',
                'Closed with non-monetary relief'
            ) then true
            when cleaned.company_response in (
                'Closed with explanation',
                'Untimely response'
            ) then false
        end                                                    as is_relief,

        product_groups.product_group,
        product_groups.is_credit_reporting

    from cleaned
    left join product_groups
        on cleaned.product = product_groups.product

)

select * from final
