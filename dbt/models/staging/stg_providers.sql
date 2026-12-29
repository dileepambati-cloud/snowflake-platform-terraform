select
    provider_npi,
    trim(provider_name)   as provider_name,
    specialty,
    provider_type,
    upper(state)          as state
from {{ source('providers', 'providers') }}
