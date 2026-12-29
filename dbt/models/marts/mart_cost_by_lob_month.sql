-- Monthly paid cost per line of business, medical + pharmacy. No member-level columns,
-- so this is the table most reporting should start from.
with medical as (
    select
        service_month                 as month,
        line_of_business,
        sum(paid_amount)              as medical_paid,
        count(*)                      as medical_claims,
        count(distinct member_id)     as members_with_medical
    from {{ ref('fct_medical_claims') }}
    where claim_status = 'PAID'
    group by 1, 2
),

pharmacy as (
    select
        fill_month                    as month,
        line_of_business,
        sum(paid_amount)              as rx_paid,
        count(*)                      as rx_claims
    from {{ ref('fct_pharmacy_claims') }}
    group by 1, 2
)

select
    coalesce(m.month, p.month)                              as month,
    coalesce(m.line_of_business, p.line_of_business)        as line_of_business,
    zeroifnull(m.medical_paid)                              as medical_paid,
    zeroifnull(p.rx_paid)                                   as rx_paid,
    zeroifnull(m.medical_paid) + zeroifnull(p.rx_paid)      as total_paid,
    zeroifnull(m.medical_claims)                            as medical_claims,
    zeroifnull(p.rx_claims)                                 as rx_claims,
    zeroifnull(m.members_with_medical)                      as members_with_medical
from medical m
full outer join pharmacy p
    on p.month = m.month and p.line_of_business = m.line_of_business
