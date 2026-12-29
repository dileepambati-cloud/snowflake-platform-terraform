# Snowflake Platform with Terraform

[![CI](https://github.com/dileepambati-cloud/snowflake-platform-terraform/actions/workflows/ci.yml/badge.svg)](https://github.com/dileepambati-cloud/snowflake-platform-terraform/actions/workflows/ci.yml)
[![Deploy](https://github.com/dileepambati-cloud/snowflake-platform-terraform/actions/workflows/deploy.yml/badge.svg)](https://github.com/dileepambati-cloud/snowflake-platform-terraform/actions/workflows/deploy.yml)
![Terraform](https://img.shields.io/badge/Terraform-1.9-7B42BC)
![Snowflake provider](https://img.shields.io/badge/snowflakedb%2Fsnowflake-2.x-29B5E8)
![License](https://img.shields.io/badge/license-MIT-green)

A healthcare data platform on Snowflake, defined entirely as code: databases, schemas, warehouses,
role-based access, PHI masking and cost controls - reviewed in pull requests and rolled out to dev
and prod by CI, instead of clicked together in the UI.

> No real data. The sample claims/eligibility data used later is synthetic.

## Why

Clicking objects together in Snowsight works for one person and one environment. It stops working
when there's a dev and a prod that should match, several people changing grants, and an auditor
asking who can see patient data and since when. With Terraform:

- every change is a reviewed diff (`terraform plan` on the pull request)
- dev and prod are built from the same modules, only sizes and retention differ
- access and masking rules are readable in one place, with history in git

## Layout

```
modules/
  warehouse/      one warehouse - cheap defaults, size and auto-suspend guard rails
  database/       a database and its schemas
  platform/       one whole environment built from the modules above (+ tests/)
  rbac/           access roles, functional roles, service users, user grants (+ tests/)
  governance/     PHI tag + masking, row access by line of business, cost-center tags (+ tests/)
  cost_controls/  monthly credit budget per warehouse (+ tests/)
environments/
  dev/            calls platform with dev settings
  prod/           same platform, bigger warehouses, 7-day Time Travel
bootstrap/        one-time SQL: the TERRAFORM_CI user the pipeline logs in as
load/             synthetic source data for RAW, loaded as the LOADER service user
dbt/              staging -> intermediate -> marts, PHI tags and row access applied in post-hooks
docs/setup.md     connecting the pipeline to a Snowflake account and HCP Terraform
```

## What one environment contains

| Object | Dev | Prod | Purpose |
|---|---|---|---|
| `<ENV>_RAW` | ✓ | ✓ | Source data as delivered - schemas `CLAIMS`, `ELIGIBILITY`, `PHARMACY`, `PROVIDERS` |
| `<ENV>_ANALYTICS` | ✓ | ✓ | dbt output - `STAGING`, `INTERMEDIATE`, `MARTS` |
| `<ENV>_LOADING_WH` | XSMALL | SMALL | ingestion |
| `<ENV>_TRANSFORM_WH` | XSMALL | MEDIUM | dbt builds |
| `<ENV>_REPORTING_WH` | XSMALL | SMALL | BI / analysts |
| Time Travel | 1 day | 7 days | |

One warehouse per workload, so a heavy dbt run never slows a dashboard and the bill shows who spent
what. All warehouses start suspended and suspend after 60 seconds idle.

Tables are **not** managed by Terraform - dbt and SQL migrations own those. Terraform owns the
containers, compute, and who can use them.

## Access control

Standard Snowflake pattern: **privileges go to access roles, people and services get functional
roles.** "Who can read RAW?" is then a question about one role instead of fifty users.

```
 users / service users          functional roles                 access roles                      objects
 ─────────────────────          ────────────────                 ────────────                      ───────
 DEV_LOADER_SVC ─────────────> DEV_LOADER ─────────┬──────────> DEV_RAW_WRITE ──(inherits)──> DEV_RAW_READ ──> DEV_RAW
                                                   └──────────> DEV_LOADING_WH_USAGE ─────────────────────────> DEV_LOADING_WH
 DEV_DBT_SVC ────────────────> DEV_TRANSFORMER ────┬──────────> DEV_RAW_READ
                                                   ├──────────> DEV_ANALYTICS_WRITE ──> DEV_ANALYTICS_READ ──> DEV_ANALYTICS
                                                   └──────────> DEV_TRANSFORM_WH_USAGE
 analysts ───────────────────> DEV_ANALYST ────────┬──────────> DEV_ANALYTICS_MARTS_READ ──────────────────────> DEV_ANALYTICS.MARTS
                                                   └──────────> DEV_REPORTING_WH_USAGE
 care management ────────────> DEV_CARE_ANALYST ──> same as DEV_ANALYST + DEV_PHI_READER
 data engineers ─────────────> DEV_ENGINEER ──────> write RAW + ANALYTICS, all three warehouses

 every functional role ──> SYSADMIN
```

| Functional role | Can | Can't |
|---|---|---|
| `LOADER` | write RAW, use the loading warehouse | read ANALYTICS |
| `TRANSFORMER` (dbt) | read RAW, build ANALYTICS | change RAW |
| `ANALYST` | read the finished `MARTS` | see RAW (patient-level source data), see PHI, write anything |
| `CARE_ANALYST` | read `MARTS` with real member details (outreach work) | see RAW, write anything |
| `ENGINEER` | read/write both databases, all warehouses | see PHI unmasked |

- READ = `USAGE` on the database and schemas, `SELECT` on tables and views - **current and future**,
  so a table dbt creates tomorrow is readable without anyone touching grants
- WRITE inherits READ and adds `CREATE TABLE/VIEW/STAGE/FILE FORMAT/PIPE` and `INSERT/UPDATE/DELETE/TRUNCATE`
- the two pipeline users are **service users**: no password at all, key-pair only; only the public
  key is in Terraform, the private key lives in the CI / orchestrator secret store
- people already exist (SSO / SCIM); Terraform only maps them to functional roles, and refuses to
  hand out anything else (`ACCOUNTADMIN` in that map fails the plan)
- roles and grants are applied with a separate `SECURITYADMIN` provider; databases and warehouses
  with `SYSADMIN`

## Governance

### PHI masking

Sensitive columns are found by **tag**, not by a list of column names. dbt tags each column when it
builds a model (`PHI = 'NAME'`, `'DOB'`, ...; `PHI_ID = 'MEMBER_ID'`), and the masking policies are attached to
the tags themselves - so a column is masked the moment it is tagged, and nobody has to remember to add
it to a policy.

| Column tagged | `<ENV>_PHI_READER` sees | Everyone else sees |
|---|---|---|
| `PHI`: `NAME`, `ADDRESS`, `PHONE`, `EMAIL`, `SSN` | real value | `***MASKED***` |
| `PHI_ID`: `MEMBER_ID`, `SUBSCRIBER_ID`, `MRN` | real value | SHA-256 hash - still countable and joinable |
| `PHI`: `DOB` (date) | real date | Jan 1 of the birth year - age bands still work |

Identifiers have their own tag on purpose: one policy that checked the tag's value to decide
"hash or hide" would need the tag to exist before the policy, while the tag needs the policy.
Snowflake rejects that loop at create time - the first live deploy caught it.

Who holds `PHI_READER`: dbt (`TRANSFORMER`, it has to build from real values, otherwise `***` gets
written into the marts) and `CARE_ANALYST`. Engineers don't - building pipelines doesn't need real names.

Admins do: every functional role rolls up to `SYSADMIN`, and new accounts turn on all of a user's
roles at once (default secondary roles = ALL), so anyone holding `SYSADMIN` or `ACCOUNTADMIN`
sees unmasked values. That is a deliberate choice here - keep admin users few and audited. To
mask for admins too, stop granting `TRANSFORMER` / `CARE_ANALYST` to `SYSADMIN`.

Checked on the live dev environment with a tagged test table (secondary roles off):

| Seen as | Name | Date of birth | Member ID |
|---|---|---|---|
| `DEV_ANALYST` | `***MASKED***` | 1984-01-01 | `7591493c4f2a...` (hash) |
| `DEV_CARE_ANALYST` | Jane Doe | 1984-06-12 | M001 |

### Row access

`LINE_OF_BUSINESS_ACCESS` goes on marts with a `line_of_business` column. It is **deny by default**:

- `TRANSFORMER` and `ENGINEER` see every row
- each other role sees only the lines listed for it in `lob_access` (COMMERCIAL, MEDICARE, MEDICAID)
- a role that isn't listed sees nothing

dbt gets `APPLY` on the PHI tag and on this policy (and nothing account-wide), because it owns the
tables it builds and attaches them in model post-hooks.

### Cost controls

Each warehouse has its own monthly resource monitor:

| | Dev credits | Prod credits | At 75% / 90% | At 100% | At 110% |
|---|---|---|---|---|---|
| `LOADING` | 10 | 30 | email | suspend (running queries finish) | suspend now, cancel queries |
| `TRANSFORM` | 20 | 60 | email | suspend | suspend now |
| `REPORTING` | 10 | 40 | email | suspend | suspend now |

Warehouses also carry a `COST_CENTER` tag (INGESTION / TRANSFORMATION / REPORTING) so the bill can
be split by workload. Resource monitors can only be created by `ACCOUNTADMIN`, so that role gets
its own provider used by this one module and nothing else.

## Sample data and dbt

`load/` generates synthetic source data inside Snowflake (no files, no real people) and loads it
into RAW as `DEV_LOADER_SVC`: 5,000 members, 300 providers, 40,000 medical claims, 15,000
pharmacy fills. `dbt/` then builds the ANALYTICS layers as `DEV_DBT_SVC`:

```
RAW (loader)                 STAGING (views)          INTERMEDIATE (views)            MARTS (tables)
ELIGIBILITY.MEMBERS   ──>    stg_members      ─┐                                  ┌─> dim_member            PHI / PHI_ID tagged
PROVIDERS.PROVIDERS   ──>    stg_providers    ─┼──> int_medical_claims_enriched ──┼─> dim_provider
CLAIMS.MEDICAL_CLAIMS ──>    stg_medical_claims┘                                  ├─> fct_medical_claims     row access by LOB
PHARMACY.RX_CLAIMS    ──>    stg_rx_claims  ──────────────────────────────────────┼─> fct_pharmacy_claims
                                                                                  └─> mart_cost_by_lob_month  no PHI
```

- governance is applied by dbt, which owns the tables: columns marked `meta: {phi: NAME}` /
  `{phi_id: MEMBER_ID}` in the yml get the tags, and any mart with `line_of_business` gets the
  row access policy - in post-hooks, so a rebuilt table never comes back unprotected
- tests: keys unique / not null, accepted values, every claim's member and provider exists, paid
  never above allowed, and the monthly mart adds up to the claims
- in the pipeline dbt runs **between dev and prod**: merge -> apply dev -> load (first time) ->
  `dbt build` on dev -> prod approval. A failing model or test blocks prod
- on a pull request, `dbt parse` checks the project without touching Snowflake

First live run on dev: RAW loaded (5,000 / 300 / 40,000 / 15,000 rows), `dbt build` 41 of 41
passed (10 models, 31 tests). Reading the dbt-built marts as `DEV_ANALYST`:

| `dim_member` column | Analyst sees |
|---|---|
| `member_id` | `9dc49b6cb9cb...` (hash - still joins to the claim facts) |
| `first_name`, `last_name` | `***MASKED***` |
| `date_of_birth` | Jan 1 of the birth year |
| `age_band`, `line_of_business` | real values |

and `mart_cost_by_lob_month` with no masking at all (no PHI in it), filtered by the row access
policy to the lines of business the role is allowed.

## Guard rails

Mistakes are caught before anything reaches Snowflake:

- names must follow the convention (`DEV_RAW`, `PROD_TRANSFORM_WH`)
- warehouse sizes are XSMALL to XLARGE only; auto-suspend must be 60-600 s
- environment must be `dev` or `prod`
- lines of business are COMMERCIAL / MEDICARE / MEDICAID only
- every warehouse needs a credit budget; warnings must come before the suspend, and the hard stop after it

## CI

Runs without a Snowflake account:

| Step | What it checks |
|---|---|
| `terraform fmt -check` | formatting |
| `tflint` | lint rules (recommended preset + naming convention) |
| `terraform validate` | each environment against the real provider schema |
| `terraform test` | module tests with a **mocked** provider - naming, sizes, retention, least-privilege access, masking and row rules, budgets, and that bad input is rejected |

### Deploy

| When | What happens |
|---|---|
| pull request | `terraform plan` for dev and prod, posted as a comment on the PR (updated on every push) |
| merge to `main` | `terraform apply` to dev, then waits for an approval on the `prod` environment before applying prod |

- state is in HCP Terraform (one workspace per environment, locked during runs); the workspaces use
  Local execution, so the Snowflake key only lives in GitHub secrets
- Terraform logs in as `TERRAFORM_CI`, a key-pair-only service user created once by
  [`bootstrap/terraform_ci_user.sql`](bootstrap/terraform_ci_user.sql)
- until the secrets exist the deploy jobs skip themselves instead of failing

What the first live deploy caught that the mocked tests could not:

1. a masking policy that read its own tag's value - Snowflake can't create that pair (fixed by the
   separate `PHI_ID` tag)
2. the provider needs a warehouse for metadata queries (fixed with `TERRAFORM_WH` in the bootstrap)

Dev took both hits; prod was applied afterwards from a clean plan (105 objects) behind the approval.
All six warehouses came up with their resource monitor attached.

## Run it

Full setup, step by step: [docs/setup.md](docs/setup.md). Short version from a laptop:

```bash
terraform login
export TF_CLOUD_ORGANIZATION=<your org>   # plus the SNOWFLAKE_* variables from docs/setup.md
cd environments/dev
terraform init
terraform plan
```

## Roadmap

- [x] Modules for warehouses and databases, dev/prod environments, CI with mocked-provider tests
- [x] Role-based access: access roles + functional roles, users, key-pair service user
- [x] Governance: PHI masking policies, row access policy, tags, resource monitors
- [x] Plan on pull request, apply on merge (dev, then prod with approval) - live on a Snowflake trial account
- [x] Load sample data and run dbt on the platform - live on dev, gating prod

## What I'd add next

- prod service-user keys and a prod dbt run after the prod apply
- dbt source freshness as a scheduled job, alerting when a feed stops arriving
- a mapping table for row access (role -> lines of business) instead of the Terraform variable,
  once more than a handful of roles need different slices

## License

MIT
