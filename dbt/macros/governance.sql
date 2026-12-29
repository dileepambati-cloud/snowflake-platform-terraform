{#-
  Governance hooks for marts. Terraform owns the tags and policies (GOVERNANCE schema);
  dbt owns the tables, so dbt is the one that applies them, every build.

  In a model's yml, mark columns with
      meta: {phi: NAME}         -> tag PHI       (masked to ***MASKED***, DOB -> year)
      meta: {phi_id: MEMBER_ID} -> tag PHI_ID    (hashed, still joinable)
  and models with a line_of_business column get the row access policy.
-#}

{% macro governance_schema() -%}
    {{ target.database }}.GOVERNANCE
{%- endmacro %}

{% macro apply_phi_tags() %}
    {%- if execute -%}
        {%- for col in model.columns.values() -%}
            {%- set meta = col.get('meta') or {} -%}
            {%- if meta.get('phi') -%}
                {%- do run_query("alter table " ~ this ~ " modify column " ~ col.name ~ " set tag "
                                 ~ governance_schema() ~ ".PHI = '" ~ meta.get('phi') ~ "'") -%}
            {%- elif meta.get('phi_id') -%}
                {%- do run_query("alter table " ~ this ~ " modify column " ~ col.name ~ " set tag "
                                 ~ governance_schema() ~ ".PHI_ID = '" ~ meta.get('phi_id') ~ "'") -%}
            {%- endif -%}
        {%- endfor -%}
    {%- endif -%}
    select 1
{% endmacro %}

{% macro apply_row_access() %}
    {%- if execute and 'line_of_business' in (model.columns.keys() | map('lower') | list) -%}
        {%- do run_query("alter table " ~ this ~ " add row access policy "
                         ~ governance_schema() ~ ".LINE_OF_BUSINESS_ACCESS on (line_of_business)") -%}
    {%- endif -%}
    select 1
{% endmacro %}
