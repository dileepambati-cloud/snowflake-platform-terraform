-- Claims with the member's line of business and age at service, and the provider's specialty.
select
    c.claim_id,
    c.member_id,
    c.provider_npi,
    c.service_date,
    date_trunc('month', c.service_date)                 as service_month,
    m.line_of_business,
    datediff('year', m.date_of_birth, c.service_date)   as member_age_at_service,
    p.specialty,
    c.diagnosis_code,
    c.procedure_code,
    c.billed_amount,
    c.allowed_amount,
    c.paid_amount,
    c.claim_status
from {{ ref('stg_medical_claims') }} c
join {{ ref('stg_members') }} m on m.member_id = c.member_id
left join {{ ref('stg_providers') }} p on p.provider_npi = c.provider_npi
