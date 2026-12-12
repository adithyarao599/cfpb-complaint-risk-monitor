-- dim_date: one row per calendar day. Lets reports group by month or
-- quarter and show months with zero complaints instead of skipping them.

with days as (

    select generate_series(
        '{{ var("date_spine_start") }}'::date,
        '{{ var("date_spine_end") }}'::date,
        interval '1 day'
    )::date as date_day

)

select
    date_day,
    extract(year from date_day)::int                 as year,
    extract(quarter from date_day)::int              as quarter,
    extract(month from date_day)::int                as month,
    date_trunc('month', date_day)::date              as month_start,
    to_char(date_day, 'YYYY-MM')                     as year_month,
    to_char(date_day, 'Mon')                         as month_name,
    extract(isodow from date_day)::int               as day_of_week,  -- 1 = Monday
    to_char(date_day, 'Dy')                          as day_name,
    extract(isodow from date_day) in (6, 7)          as is_weekend
from days
