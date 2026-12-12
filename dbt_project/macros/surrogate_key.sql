{#
    Build a stable key by hashing one or more columns, so dimensions and
    facts can join on one short value instead of several long text columns.

    Nulls become '' before joining: concat_ws skips nulls, so without this
    ('A', null, 'B') and ('A', 'B', null) would hash to the same key.
#}
{% macro surrogate_key(column_names) -%}
    md5(concat_ws('|'
    {%- for column_name in column_names %}, coalesce({{ column_name }}::text, ''){% endfor -%}
    ))
{%- endmacro %}
