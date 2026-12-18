# Snowflake Platform with Terraform

[![CI](https://github.com/dileepambati-cloud/snowflake-platform-terraform/actions/workflows/ci.yml/badge.svg)](https://github.com/dileepambati-cloud/snowflake-platform-terraform/actions/workflows/ci.yml)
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
environments/
  dev/            calls platform with dev settings
  prod/           same platform, bigger warehouses, 7-day Time Travel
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

## Guard rails

Mistakes are caught before anything reaches Snowflake:

- names must follow the convention (`DEV_RAW`, `PROD_TRANSFORM_WH`)
- warehouse sizes are XSMALL to XLARGE only; auto-suspend must be 60-600 s
- environment must be `dev` or `prod`

## CI

Runs without a Snowflake account:

| Step | What it checks |
|---|---|
| `terraform fmt -check` | formatting |
| `tflint` | lint rules (recommended preset + naming convention) |
| `terraform validate` | each environment against the real provider schema |
| `terraform test` | module tests with a **mocked** provider - naming, sizes, retention, and that bad input is rejected |

## Run it

```bash
cd environments/dev
terraform init
terraform plan      # needs Snowflake credentials in environment variables (see main.tf)
```

## Roadmap

- [x] Modules for warehouses and databases, dev/prod environments, CI with mocked-provider tests
- [ ] Role-based access: access roles + functional roles, users, key-pair service user
- [ ] Governance: PHI masking policies, row access policy, tags, resource monitors
- [ ] Plan on pull request, apply on merge (dev, then prod with approval)
- [ ] Load sample data and run dbt on the platform

## License

MIT
