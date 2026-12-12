{#
    By default dbt names a custom schema "<target schema>_<custom schema>",
    for example "staging_marts". We want the plain names raw / staging /
    marts that docker/init created, so use the custom schema as given.
#}
{% macro generate_schema_name(custom_schema_name, node) -%}
    {%- if custom_schema_name is none -%}
        {{ target.schema }}
    {%- else -%}
        {{ custom_schema_name | trim }}
    {%- endif -%}
{%- endmacro %}
