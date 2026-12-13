{#
    Generic test: the listed columns together must be unique, which is how
    we check a table's grain (for example one row per month and product).
    Returns each duplicated combination; passes when none come back.
#}
{% test unique_combination_of_columns(model, combination_of_columns) %}

select
    {{ combination_of_columns | join(', ') }},
    count(*) as row_count
from {{ model }}
group by {{ combination_of_columns | join(', ') }}
having count(*) > 1

{% endtest %}
