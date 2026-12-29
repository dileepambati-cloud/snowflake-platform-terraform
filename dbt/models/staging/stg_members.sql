select
    member_id,
    initcap(trim(first_name))       as first_name,
    initcap(trim(last_name))        as last_name,
    date_of_birth,
    upper(gender)                   as gender,
    upper(state)                    as state,
    zip_code,
    upper(line_of_business)         as line_of_business,
    enrollment_start,
    enrollment_end,
    enrollment_end is null          as is_active,
    _loaded_at
from {{ source('eligibility', 'members') }}
