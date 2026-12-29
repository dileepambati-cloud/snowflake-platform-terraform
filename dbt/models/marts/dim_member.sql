select
    member_id,
    first_name,
    last_name,
    date_of_birth,
    gender,
    state,
    zip_code,
    line_of_business,
    enrollment_start,
    enrollment_end,
    is_active,
    case
        when datediff('year', date_of_birth, current_date) < 18 then '0-17'
        when datediff('year', date_of_birth, current_date) < 35 then '18-34'
        when datediff('year', date_of_birth, current_date) < 50 then '35-49'
        when datediff('year', date_of_birth, current_date) < 65 then '50-64'
        else '65+'
    end as age_band
from {{ ref('stg_members') }}
