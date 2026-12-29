-- Medical paid in the monthly mart must add up to the paid claims in the fact table.
with fact as (
    select sum(paid_amount) as total from {{ ref('fct_medical_claims') }} where claim_status = 'PAID'
), mart as (
    select sum(medical_paid) as total from {{ ref('mart_cost_by_lob_month') }}
)
select fact.total as fact_total, mart.total as mart_total
from fact, mart
where abs(fact.total - mart.total) > 0.01
