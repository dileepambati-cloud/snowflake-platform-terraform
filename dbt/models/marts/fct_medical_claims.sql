select
    claim_id,
    member_id,
    provider_npi,
    service_date,
    service_month,
    line_of_business,
    member_age_at_service,
    specialty,
    diagnosis_code,
    procedure_code,
    billed_amount,
    allowed_amount,
    paid_amount,
    claim_status
from {{ ref('int_medical_claims_enriched') }}
