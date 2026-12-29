select
    r.rx_claim_id,
    r.member_id,
    r.fill_date,
    date_trunc('month', r.fill_date)   as fill_month,
    m.line_of_business,
    r.ndc,
    r.drug_name,
    r.days_supply,
    r.quantity,
    r.paid_amount
from {{ ref('stg_rx_claims') }} r
join {{ ref('stg_members') }} m on m.member_id = r.member_id
