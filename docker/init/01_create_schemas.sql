-- Runs once when the database volume is first created.
-- Three layers, one schema each:
--   raw     : data exactly as the source delivered it (loaded by Python)
--   staging : cleaned, typed, renamed (dbt views)
--   marts   : business-ready tables for analysis and Power BI (dbt tables)
create schema if not exists raw;
create schema if not exists staging;
create schema if not exists marts;
