select
    claim_id,
    member_id,
    provider_npi,
    service_date,
    upper(diagnosis_code)   as diagnosis_code,
    procedure_code,
    billed_amount,
    allowed_amount,
    paid_amount,
    upper(claim_status)     as claim_status,
    _loaded_at
from {{ source('claims', 'medical_claims') }}
