"""Load the synthetic source data into <ENV>_RAW as the pipeline's LOADER service user.

    python load/load_synthetic.py --env dev            # only if RAW is still empty
    python load/load_synthetic.py --env dev --reload   # replace whatever is there

Connection comes from environment variables (key-pair auth, no passwords):
    SNOWFLAKE_ORGANIZATION_NAME, SNOWFLAKE_ACCOUNT_NAME, LOADER_PRIVATE_KEY (PEM text)
"""

import argparse
import os
import pathlib
import sys

import snowflake.connector
from cryptography.hazmat.primitives import serialization

SQL_FILE = pathlib.Path(__file__).with_name("synthetic_raw.sql")
TABLES = ["ELIGIBILITY.MEMBERS", "PROVIDERS.PROVIDERS", "CLAIMS.MEDICAL_CLAIMS", "PHARMACY.RX_CLAIMS"]


def private_key_der(pem_text: str) -> bytes:
    key = serialization.load_pem_private_key(pem_text.encode(), password=None)
    return key.private_bytes(
        encoding=serialization.Encoding.DER,
        format=serialization.PrivateFormat.PKCS8,
        encryption_algorithm=serialization.NoEncryption(),
    )


def row_count(cur, env: str, table: str) -> int:
    """Rows in a RAW table, or 0 if it doesn't exist yet."""
    schema, name = table.split(".")
    cur.execute(
        f"SELECT ROW_COUNT FROM {env}_RAW.INFORMATION_SCHEMA.TABLES WHERE TABLE_SCHEMA = %s AND TABLE_NAME = %s",
        (schema, name),
    )
    row = cur.fetchone()
    return int(row[0]) if row and row[0] is not None else 0


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--env", choices=["dev", "prod"], default="dev")
    parser.add_argument("--reload", action="store_true", help="replace existing sample data")
    args = parser.parse_args()
    env = args.env.upper()

    missing = [v for v in ("SNOWFLAKE_ORGANIZATION_NAME", "SNOWFLAKE_ACCOUNT_NAME", "LOADER_PRIVATE_KEY") if not os.environ.get(v)]
    if missing:
        print(f"missing environment variables: {', '.join(missing)}", file=sys.stderr)
        return 2

    conn = snowflake.connector.connect(
        account=f"{os.environ['SNOWFLAKE_ORGANIZATION_NAME']}-{os.environ['SNOWFLAKE_ACCOUNT_NAME']}",
        user=f"{env}_LOADER_SVC",
        private_key=private_key_der(os.environ["LOADER_PRIVATE_KEY"]),
        role=f"{env}_LOADER",
        warehouse=f"{env}_LOADING_WH",
        session_parameters={"QUERY_TAG": "load_synthetic"},
    )
    try:
        cur = conn.cursor()
        if not args.reload and all(row_count(cur, env, t) > 0 for t in TABLES):
            print(f"{env}_RAW already has sample data - nothing to do (use --reload to replace it)")
        else:
            sql = SQL_FILE.read_text().replace("{ENV}", env)
            for result in conn.execute_string(sql, remove_comments=True):
                result.close()

        for table in TABLES:
            print(f"{env}_RAW.{table}: {row_count(cur, env, table):,} rows")
    finally:
        conn.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
