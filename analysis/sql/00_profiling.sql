-- =============================================================================
-- 00_profiling.sql
-- Business question: what does the raw complaint data look like before we model it?
--   Size, date range, missing values, value distributions and odd values.
-- Approach: one query per question against raw.complaints (all columns are text,
--   exactly as delivered by the CFPB API; the API writes missing values as 'None').
-- How to read: run each query separately. Results are recorded in
--   docs/DATA_DICTIONARY.md ("Profiling results").
-- =============================================================================


-- 1. Size and date range ------------------------------------------------------
select
    count(*)                              as total_rows,
    count(distinct complaint_id)          as distinct_ids,
    min(left(date_received, 10))          as first_date_received,
    max(left(date_received, 10))          as last_date_received,
    count(distinct left(date_received, 10)) as distinct_days
from raw.complaints;


-- 2. Missing rate per column (NULL, empty or the API's literal 'None') --------
with flags as (
    select
        (coalesce(nullif(date_received, 'None'), '') = '')::int           as date_received,
        (coalesce(nullif(product, 'None'), '') = '')::int                 as product,
        (coalesce(nullif(sub_product, 'None'), '') = '')::int             as sub_product,
        (coalesce(nullif(issue, 'None'), '') = '')::int                   as issue,
        (coalesce(nullif(sub_issue, 'None'), '') = '')::int               as sub_issue,
        (coalesce(nullif(company_public_response, 'None'), '') = '')::int as company_public_response,
        (coalesce(nullif(company, 'None'), '') = '')::int                 as company,
        (coalesce(nullif(state, 'None'), '') = '')::int                   as state,
        (coalesce(nullif(zip_code, 'None'), '') = '')::int                as zip_code,
        (coalesce(nullif(tags, 'None'), '') = '')::int                    as tags,
        (coalesce(nullif(submitted_via, 'None'), '') = '')::int           as submitted_via,
        (coalesce(nullif(date_sent_to_company, 'None'), '') = '')::int    as date_sent_to_company,
        (coalesce(nullif(company_response, 'None'), '') = '')::int        as company_response,
        (coalesce(nullif(timely_response, 'None'), '') = '')::int         as timely_response
    from raw.complaints
)
select
    round(100.0 * avg(date_received), 2)           as date_received_pct,
    round(100.0 * avg(product), 2)                 as product_pct,
    round(100.0 * avg(sub_product), 2)             as sub_product_pct,
    round(100.0 * avg(issue), 2)                   as issue_pct,
    round(100.0 * avg(sub_issue), 2)               as sub_issue_pct,
    round(100.0 * avg(company_public_response), 2) as company_public_response_pct,
    round(100.0 * avg(company), 2)                 as company_pct,
    round(100.0 * avg(state), 2)                   as state_pct,
    round(100.0 * avg(zip_code), 2)                as zip_code_pct,
    round(100.0 * avg(tags), 2)                    as tags_pct,
    round(100.0 * avg(submitted_via), 2)           as submitted_via_pct,
    round(100.0 * avg(date_sent_to_company), 2)    as date_sent_to_company_pct,
    round(100.0 * avg(company_response), 2)        as company_response_pct,
    round(100.0 * avg(timely_response), 2)         as timely_response_pct
from flags;


-- 3. Complaints per month ------------------------------------------------------
select
    left(date_received, 7) as month_received,
    count(*)               as complaints
from raw.complaints
group by 1
order by 1;


-- 4. Credit reporting share of volume, by year ---------------------------------
select
    left(date_received, 4)                                         as year_received,
    count(*)                                                       as complaints,
    count(*) filter (where product ilike 'credit reporting%')      as credit_reporting,
    round(100.0 * count(*) filter (where product ilike 'credit reporting%') / count(*), 1)
                                                                   as credit_reporting_pct
from raw.complaints
group by 1
order by 1;


-- 5. Value distributions of the small categorical columns ----------------------
select 'company_response' as column_name, company_response as value, count(*) as n
from raw.complaints group by 2
union all
select 'timely_response', timely_response, count(*) from raw.complaints group by 2
union all
select 'submitted_via', submitted_via, count(*) from raw.complaints group by 2
union all
select 'product', product, count(*) from raw.complaints group by 2
order by column_name, n desc;


-- 6. Odd values ----------------------------------------------------------------
-- 6a. State values that are not two capital letters
select state, count(*) as n
from raw.complaints
where state !~ '^[A-Z]{2}$'
group by state
order by n desc;

-- 6b. ZIP code formats (digits become 9, letters become X)
select
    translate(zip_code, '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ', '9999999999XXXXXXXXXXXXXXXXXXXXXXXXXX') as zip_pattern,
    count(*) as n
from raw.complaints
group by 1
order by n desc
limit 10;

-- 6c. Sent to company before it was received (should be impossible)
select count(*) as sent_before_received
from raw.complaints
where date_sent_to_company <> 'None'
  and left(date_sent_to_company, 10) < left(date_received, 10);

-- 6d. Days from received to sent to company
with lag_days as (
    select left(date_sent_to_company, 10)::date - left(date_received, 10)::date as days
    from raw.complaints
    where date_sent_to_company <> 'None'
)
select
    percentile_cont(0.5) within group (order by days)  as median_days,
    percentile_cont(0.99) within group (order by days) as p99_days,
    max(days)                                          as max_days
from lag_days;


-- 6e. Share of complaints still "In progress", by month (recent months less settled?)
select
    left(date_received, 7)                                                        as month_received,
    count(*)                                                                      as complaints,
    round(100.0 * count(*) filter (where company_response = 'In progress') / count(*), 2) as in_progress_pct
from raw.complaints
group by 1
order by 1;


-- 7. Concentration: distinct companies and the top 10 by volume -----------------
with by_company as (
    select company, count(*) as complaints
    from raw.complaints
    group by company
)
select
    company,
    complaints,
    round(100.0 * complaints / sum(complaints) over (), 2) as share_pct,
    (select count(*) from by_company)                      as distinct_companies
from by_company
order by complaints desc
limit 10;
