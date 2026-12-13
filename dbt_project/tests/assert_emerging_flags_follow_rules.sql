-- Every flagged issue must meet all three rules (established history,
-- z-score threshold and volume floor). Guards against someone loosening
-- the flag logic by accident.
select *
from {{ ref('mart_emerging_issues') }}
where is_emerging
  and not (
        is_established
        and z_score >= {{ var("emerging_z_threshold") }}
        and complaints >= {{ var("emerging_min_complaints") }}
  )
