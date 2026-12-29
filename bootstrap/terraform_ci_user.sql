-- One-time setup, run by hand in a Snowsight worksheet as ACCOUNTADMIN.
-- Creates the user GitHub Actions connects as. Everything else is built by Terraform.
--
-- Before running: generate a key pair on your machine (see docs/setup.md) and paste the
-- PUBLIC key below, without the BEGIN/END lines and without line breaks.
-- The private key never goes into Snowflake or into this repo - only into GitHub secrets.

USE ROLE ACCOUNTADMIN;

CREATE USER IF NOT EXISTS TERRAFORM_CI
  TYPE = SERVICE                       -- no password, no MFA prompts, key-pair only
  RSA_PUBLIC_KEY = '<paste public key here>'
  DEFAULT_ROLE = SYSADMIN
  COMMENT = 'GitHub Actions: terraform plan/apply for snowflake-platform-terraform';

-- The three roles the environments use as providers:
--   SYSADMIN       databases, schemas, warehouses, policies, tags
--   SECURITYADMIN  roles, users, grants
--   ACCOUNTADMIN   resource monitors only (Snowflake allows nothing else to create them)
GRANT ROLE SYSADMIN      TO USER TERRAFORM_CI;
GRANT ROLE SECURITYADMIN TO USER TERRAFORM_CI;
GRANT ROLE ACCOUNTADMIN  TO USER TERRAFORM_CI;

-- In a company account ACCOUNTADMIN for CI would be a conversation with security; the
-- usual alternatives are a separate admin pipeline for monitors, or creating them by hand.
-- For a trial account this keeps everything in one pipeline.

-- The provider runs small metadata queries (e.g. reading tag/policy references) that need
-- a running warehouse. Give it its own tiny one so it never borrows a workload warehouse.
CREATE WAREHOUSE IF NOT EXISTS TERRAFORM_WH
  WAREHOUSE_SIZE = XSMALL
  AUTO_SUSPEND = 60
  AUTO_RESUME = TRUE
  INITIALLY_SUSPENDED = TRUE
  COMMENT = 'Metadata queries run by the Terraform provider';
GRANT USAGE ON WAREHOUSE TERRAFORM_WH TO ROLE SYSADMIN;
GRANT USAGE ON WAREHOUSE TERRAFORM_WH TO ROLE SECURITYADMIN;
ALTER USER TERRAFORM_CI SET DEFAULT_WAREHOUSE = TERRAFORM_WH;

-- Check it worked: should list the three grants above.
SHOW GRANTS TO USER TERRAFORM_CI;

-- Gives you the two values GitHub needs (SNOWFLAKE_ORGANIZATION_NAME, SNOWFLAKE_ACCOUNT_NAME).
SELECT CURRENT_ORGANIZATION_NAME() AS organization_name, CURRENT_ACCOUNT_NAME() AS account_name;
