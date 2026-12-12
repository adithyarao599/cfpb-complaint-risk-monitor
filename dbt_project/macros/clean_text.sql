{#
    The CFPB API writes a missing value as the literal text 'None', and some
    fields can be blank. Turn both into a real SQL null after trimming, so
    "is null" and count(column) behave as expected downstream.
#}
{% macro clean_text(column_name) -%}
    nullif(nullif(trim({{ column_name }}), ''), 'None')
{%- endmacro %}
