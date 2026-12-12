-- dim_state: one row per USPS code a complaint can carry.
-- Census codes and populations come from the census_states seed. Five codes
-- seen in the complaints are not in the Census list; their names below are
-- typed by hand from the USPS state and territory abbreviations list.

with census as (

    select
        state_code,
        state_fips,
        state_name,
        population_2024,
        population_2025
    from {{ ref('census_states') }}

),

non_census_codes as (

    select * from (
        values
            ('AA', 'Armed Forces Americas', 'Military mail'),
            ('AE', 'Armed Forces Europe, Middle East, Africa and Canada', 'Military mail'),
            ('AP', 'Armed Forces Pacific', 'Military mail'),
            ('FM', 'Federated States of Micronesia', 'Freely associated state'),
            ('PW', 'Palau', 'Freely associated state')
    ) as codes (state_code, state_name, state_type)

),

combined as (

    select
        state_code,
        state_fips,
        state_name,
        case
            when state_code = 'DC' then 'District'
            when state_fips::int <= 56 then 'State'
            else 'Territory'
        end              as state_type,
        population_2024,
        population_2025
    from census

    union all

    select
        state_code,
        null::text       as state_fips,
        state_name,
        state_type,
        null::bigint     as population_2024,
        null::bigint     as population_2025
    from non_census_codes

)

select
    state_code,
    state_fips,
    state_name,
    state_type,
    population_2024,
    population_2025,
    -- Per-capita rates are only meaningful where Census gives a population.
    population_2025 is not null as has_population
from combined
