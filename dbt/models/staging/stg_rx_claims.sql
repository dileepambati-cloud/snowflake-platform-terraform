select
    rx_claim_id,
    member_id,
    fill_date,
    ndc,
    drug_name,
    days_supply,
    quantity,
    paid_amount
from {{ source('pharmacy', 'rx_claims') }}
