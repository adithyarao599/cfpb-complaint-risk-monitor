-- 02_cohort_response_maturity.sql
-- Pattern : cohort / vintage view.
-- Question: how does a month's complaint outcome look depending on how old
--           the cohort was when we downloaded it (2026-12-12)?
-- Why     : we only have one snapshot, so each received-month cohort is seen
--           at a different age. Young cohorts are still "In progress", and
--           the ones already closed may close differently. This is the
--           evidence for the response maturity cutoff (ADR-012).
-- Run     : against marts after `dbt build`.

with cohorts as (

    select
        month_start                                              as cohort_month,
        count(*)                                                 as complaints,
        count(*) filter (where is_in_progress)                   as in_progress,
        count(*) filter (where is_relief is not null)            as closed,
        avg(is_relief::int)                                      as relief_rate_of_closed,
        avg(is_timely::int)                                      as timely_rate
    from marts.fct_complaints
    group by month_start

)

select
    cohort_month,
    -- Age in whole months at the download date.
    (extract(year from age(date '2026-12-12', cohort_month)) * 12
        + extract(month from age(date '2026-12-12', cohort_month)))::int as cohort_age_months,
    complaints,
    round(in_progress::numeric / complaints, 4)                  as in_progress_share,
    round(relief_rate_of_closed, 4)                              as relief_rate_of_closed,
    round(timely_rate, 4)                                        as timely_rate
from cohorts
order by cohort_month;
