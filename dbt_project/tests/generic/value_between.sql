{#
    Generic test: every non-null value must lie between min_value and
    max_value (inclusive). Used for rates, which must stay within 0 and 1.
#}
{% test value_between(model, column_name, min_value, max_value) %}

select {{ column_name }}
from {{ model }}
where {{ column_name }} < {{ min_value }}
   or {{ column_name }} > {{ max_value }}

{% endtest %}
