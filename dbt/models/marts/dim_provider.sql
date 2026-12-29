select
    provider_npi,
    provider_name,
    specialty,
    provider_type,
    state
from {{ ref('stg_providers') }}
