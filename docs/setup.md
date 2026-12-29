# Setup: connecting the pipeline to a real Snowflake account

About 30 minutes, once. After this, every pull request shows a `terraform plan` for dev and prod,
and every merge applies it.

```
 pull request ──> GitHub Actions ──> terraform plan (dev, prod) ──> comment on the PR
 merge to main ─> GitHub Actions ──> apply dev ──> [approval] ──> apply prod
                       │                    │
                       │ state              │ key-pair login as TERRAFORM_CI
                       ▼                    ▼
                 HCP Terraform           Snowflake
```

## 1. Snowflake trial account

1. Sign up at signup.snowflake.com.
2. Pick **Enterprise** edition. Masking policies, row access policies and tag-based masking
   need Enterprise; on Standard the governance module fails.
3. Any cloud and region works. Note the account URL it gives you.

## 2. Key pair for the CI user

On your own machine, not in the repo folder:

```bash
openssl genrsa 2048 | openssl pkcs8 -topk8 -inform PEM -out terraform_ci_key.p8 -nocrypt
openssl rsa -in terraform_ci_key.p8 -pubout -out terraform_ci_key.pub
```

- `terraform_ci_key.p8` is the **private** key: it goes into a GitHub secret and nowhere else.
- `terraform_ci_key.pub` is the **public** key: it goes into Snowflake.

(`*.p8` and `*.pem` are in `.gitignore`, but keep the files outside the repo anyway.)

## 3. Create the CI user in Snowflake

1. Open a worksheet in Snowsight, role ACCOUNTADMIN.
2. Paste [`bootstrap/terraform_ci_user.sql`](../bootstrap/terraform_ci_user.sql).
3. Replace `<paste public key here>` with the contents of `terraform_ci_key.pub`, without the
   `-----BEGIN/END PUBLIC KEY-----` lines and joined into one line.
4. Run it all. The last query prints your organization name and account name - keep them for step 5.

## 4. HCP Terraform (state)

1. Sign up at app.terraform.io (free tier) and create an organization.
2. Create two workspaces, type **CLI-driven**: `snowflake-platform-dev` and `snowflake-platform-prod`.
3. In each workspace: Settings -> General -> Execution Mode -> **Local**. Plans then run in
   GitHub Actions with the Snowflake key, and HCP only stores the state.
4. User settings -> Tokens -> create an API token.

## 5. GitHub secrets and variables

Repo -> Settings -> Secrets and variables -> Actions.

| Kind | Name | Value |
|---|---|---|
| Secret | `TF_API_TOKEN` | the HCP Terraform token |
| Secret | `SNOWFLAKE_ORGANIZATION_NAME` | from step 3 |
| Secret | `SNOWFLAKE_ACCOUNT_NAME` | from step 3 |
| Secret | `SNOWFLAKE_USER` | `TERRAFORM_CI` |
| Secret | `SNOWFLAKE_PRIVATE_KEY` | the whole `terraform_ci_key.p8` file, BEGIN/END lines included |
| Variable | `TF_CLOUD_ORGANIZATION` | your HCP organization name |

## 6. Environments and the prod approval

Repo -> Settings -> Environments:

- `dev`: no rules.
- `prod`: **Required reviewers** -> add yourself. A merge then applies dev straight away and
  waits for your click before touching prod.

## 7. First run

Actions -> Deploy -> Run workflow (on `main`). Dev is created, then the run waits for your
approval for prod. After that, open a pull request with any change under `environments/` or
`modules/` and the plan appears as a comment.

## 8. Keys for the pipeline service users (sample data + dbt)

Terraform creates `DEV_LOADER_SVC` (loads RAW) and `DEV_DBT_SVC` (runs dbt). Each gets its own
key pair, made the same way as in step 2:

```bash
for n in dev_loader_svc dev_dbt_svc; do
  openssl genrsa 2048 | openssl pkcs8 -topk8 -inform PEM -out $n.p8 -nocrypt
  openssl rsa -in $n.p8 -pubout -out $n.pub
done
```

| Kind | Name | Value |
|---|---|---|
| Variable | `SERVICE_USER_PUBLIC_KEYS_DEV` | `{"LOADER":"<dev_loader_svc.pub body>","DBT":"<dev_dbt_svc.pub body>"}` (one line, no BEGIN/END) |
| Secret | `DEV_LOADER_PRIVATE_KEY` | the whole `dev_loader_svc.p8` |
| Secret | `DEV_DBT_PRIVATE_KEY` | the whole `dev_dbt_svc.p8` |

On Windows, `cmd /c clip < dev_dbt_svc.p8` copies a key file to the clipboard for pasting.

The next deploy puts the public keys on the service users; the dbt job then loads the sample
data (first time only) and runs `dbt build` on dev before prod can be approved.

## Running it from your laptop instead

```bash
terraform login                       # HCP token
export TF_CLOUD_ORGANIZATION=<your org>
export SNOWFLAKE_ORGANIZATION_NAME=... SNOWFLAKE_ACCOUNT_NAME=... SNOWFLAKE_USER=TERRAFORM_CI
export SNOWFLAKE_AUTHENTICATOR=SNOWFLAKE_JWT
export SNOWFLAKE_PRIVATE_KEY="$(cat ~/keys/terraform_ci_key.p8)"
cd environments/dev && terraform init && terraform plan
```

## Tearing it down

`terraform destroy` in `environments/prod`, then `environments/dev`. Resource monitors and the
`TERRAFORM_CI` user can be dropped by hand afterwards. Trial credits stop on their own after 30 days.
