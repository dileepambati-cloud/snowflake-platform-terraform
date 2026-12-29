-- A claim can't pay more than was allowed, or allow more than was billed.
select claim_id, billed_amount, allowed_amount, paid_amount
from {{ ref('fct_medical_claims') }}
where paid_amount > allowed_amount
   or allowed_amount > billed_amount
