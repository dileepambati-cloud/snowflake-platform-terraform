-- Synthetic source data for {ENV}_RAW. Everything here is made up: names come from short
-- lists, IDs are sequence numbers, amounts are hash-based. No real person is in it.
--
-- Run as the LOADER role (load/load_synthetic.py does that). Deterministic: the same input
-- rows come out on every run, so dbt tests and row counts are reproducible.
-- INSERT OVERWRITE makes a re-run replace the data instead of doubling it.

-- ------------------------------------------------------------------ members (eligibility)
CREATE TABLE IF NOT EXISTS {ENV}_RAW.ELIGIBILITY.MEMBERS (
    MEMBER_ID         VARCHAR,
    FIRST_NAME        VARCHAR,
    LAST_NAME         VARCHAR,
    DATE_OF_BIRTH     DATE,
    GENDER            VARCHAR,
    STATE             VARCHAR,
    ZIP_CODE          VARCHAR,
    LINE_OF_BUSINESS  VARCHAR,
    ENROLLMENT_START  DATE,
    ENROLLMENT_END    DATE,
    _LOADED_AT        TIMESTAMP_NTZ
);

INSERT OVERWRITE INTO {ENV}_RAW.ELIGIBILITY.MEMBERS
WITH g AS (
    SELECT SEQ4() AS n FROM TABLE(GENERATOR(ROWCOUNT => 5000))
), h AS (
    SELECT n,
           ABS(MOD(HASH(n, 'a'), 1000000007)) AS h1,
           ABS(MOD(HASH(n, 'b'), 1000000007)) AS h2,
           ABS(MOD(HASH(n, 'c'), 1000000007)) AS h3,
           ABS(MOD(HASH(n, 'd'), 1000000007)) AS h4
    FROM g
), l AS (
    SELECT *,
           CASE WHEN MOD(h3, 10) < 6 THEN 'COMMERCIAL'
                WHEN MOD(h3, 10) < 8 THEN 'MEDICARE'
                ELSE 'MEDICAID' END AS lob
    FROM h
)
SELECT
    'M' || LPAD(TO_VARCHAR(n + 1), 7, '0'),
    ARRAY_CONSTRUCT('James', 'Mary', 'Robert', 'Patricia', 'John', 'Jennifer', 'Michael', 'Linda',
                    'David', 'Elizabeth', 'Carlos', 'Maria', 'Wei', 'Priya', 'Ahmed', 'Fatima',
                    'Daniel', 'Sarah', 'Kevin', 'Aisha')[MOD(h1, 20)]::VARCHAR,
    ARRAY_CONSTRUCT('Smith', 'Johnson', 'Williams', 'Brown', 'Jones', 'Garcia', 'Miller', 'Davis',
                    'Rodriguez', 'Martinez', 'Patel', 'Nguyen', 'Kim', 'Lee', 'Clark', 'Lewis',
                    'Walker', 'Hall', 'Young', 'King')[MOD(h2, 20)]::VARCHAR,
    CASE lob
        WHEN 'MEDICARE'   THEN DATEADD(day, -(65 * 365 + MOD(h4, 25 * 365)), '2026-01-01'::DATE)
        WHEN 'COMMERCIAL' THEN DATEADD(day, -(18 * 365 + MOD(h4, 46 * 365)), '2026-01-01'::DATE)
        ELSE                   DATEADD(day, -MOD(h4, 64 * 365), '2026-01-01'::DATE)
    END,
    IFF(MOD(h1, 2) = 0, 'F', 'M'),
    ARRAY_CONSTRUCT('IL', 'TN', 'TX', 'GA', 'CA', 'NY', 'FL', 'OH')[MOD(h2, 8)]::VARCHAR,
    LPAD(TO_VARCHAR(MOD(h3, 99999)), 5, '0'),
    lob,
    DATEADD(month, -MOD(h4, 36), '2026-01-01'::DATE),
    IFF(MOD(h1, 100) < 15, DATEADD(month, 6 + MOD(h2, 12), DATEADD(month, -MOD(h4, 36), '2026-01-01'::DATE)), NULL),
    CURRENT_TIMESTAMP()::TIMESTAMP_NTZ
FROM l;

-- ------------------------------------------------------------------ providers
CREATE TABLE IF NOT EXISTS {ENV}_RAW.PROVIDERS.PROVIDERS (
    PROVIDER_NPI   VARCHAR,
    PROVIDER_NAME  VARCHAR,
    SPECIALTY      VARCHAR,
    PROVIDER_TYPE  VARCHAR,
    STATE          VARCHAR,
    _LOADED_AT     TIMESTAMP_NTZ
);

INSERT OVERWRITE INTO {ENV}_RAW.PROVIDERS.PROVIDERS
WITH g AS (
    SELECT SEQ4() AS n FROM TABLE(GENERATOR(ROWCOUNT => 300))
), h AS (
    SELECT n,
           ABS(MOD(HASH(n, 'p1'), 1000000007)) AS h1,
           ABS(MOD(HASH(n, 'p2'), 1000000007)) AS h2
    FROM g
)
SELECT
    TO_VARCHAR(1000000000 + n * 7919),
    IFF(MOD(n, 5) = 0,
        ARRAY_CONSTRUCT('Lakeside', 'Riverside', 'Midtown', 'Northshore', 'Southside', 'Westview')[MOD(h1, 6)]::VARCHAR || ' Medical Group',
        'Dr. ' || ARRAY_CONSTRUCT('Alan', 'Grace', 'Omar', 'Mei', 'Ravi', 'Lucia', 'Sam', 'Nora')[MOD(h1, 8)]::VARCHAR
               || ' ' || ARRAY_CONSTRUCT('Reed', 'Shah', 'Lopez', 'Chen', 'Okafor', 'Novak', 'Ito', 'Byrne')[MOD(h2, 8)]::VARCHAR),
    ARRAY_CONSTRUCT('Family Medicine', 'Internal Medicine', 'Cardiology', 'Orthopedics', 'Pediatrics',
                    'Psychiatry', 'Radiology', 'Endocrinology', 'Physical Therapy', 'Laboratory')[MOD(h2, 10)]::VARCHAR,
    IFF(MOD(n, 5) = 0, 'ORGANIZATION', 'INDIVIDUAL'),
    ARRAY_CONSTRUCT('IL', 'TN', 'TX', 'GA', 'CA', 'NY', 'FL', 'OH')[MOD(h1, 8)]::VARCHAR,
    CURRENT_TIMESTAMP()::TIMESTAMP_NTZ
FROM h;

-- ------------------------------------------------------------------ medical claims
CREATE TABLE IF NOT EXISTS {ENV}_RAW.CLAIMS.MEDICAL_CLAIMS (
    CLAIM_ID        VARCHAR,
    MEMBER_ID       VARCHAR,
    PROVIDER_NPI    VARCHAR,
    SERVICE_DATE    DATE,
    DIAGNOSIS_CODE  VARCHAR,
    PROCEDURE_CODE  VARCHAR,
    BILLED_AMOUNT   NUMBER(12, 2),
    ALLOWED_AMOUNT  NUMBER(12, 2),
    PAID_AMOUNT     NUMBER(12, 2),
    CLAIM_STATUS    VARCHAR,
    _LOADED_AT      TIMESTAMP_NTZ
);

INSERT OVERWRITE INTO {ENV}_RAW.CLAIMS.MEDICAL_CLAIMS
WITH g AS (
    SELECT SEQ4() AS n FROM TABLE(GENERATOR(ROWCOUNT => 40000))
), h AS (
    SELECT n,
           ABS(MOD(HASH(n, 'c1'), 1000000007)) AS h1,
           ABS(MOD(HASH(n, 'c2'), 1000000007)) AS h2,
           ABS(MOD(HASH(n, 'c3'), 1000000007)) AS h3,
           ABS(MOD(HASH(n, 'c4'), 1000000007)) AS h4
    FROM g
), a AS (
    SELECT *,
           ROUND(50 + MOD(h4, 300000) / 100.0, 2) AS billed,
           CASE MOD(h1, 20) WHEN 0 THEN 'DENIED' WHEN 1 THEN 'PENDING' ELSE 'PAID' END AS status
    FROM h
)
SELECT
    'C' || LPAD(TO_VARCHAR(n + 1), 9, '0'),
    'M' || LPAD(TO_VARCHAR(MOD(h1, 5000) + 1), 7, '0'),
    TO_VARCHAR(1000000000 + MOD(h2, 300) * 7919),
    DATEADD(day, -MOD(h3, 730), '2026-12-15'::DATE),
    ARRAY_CONSTRUCT('E11.9', 'I10', 'J06.9', 'M54.5', 'F41.1', 'Z00.00', 'K21.9', 'N39.0', 'J45.909', 'E78.5')[MOD(h2, 10)]::VARCHAR,
    ARRAY_CONSTRUCT('99213', '99214', '99203', '80053', '85025', '71046', '93000', '97110', '90471', '36415')[MOD(h3, 10)]::VARCHAR,
    billed,
    ROUND(billed * 0.6, 2),
    CASE status WHEN 'PAID' THEN ROUND(billed * 0.6 * 0.85, 2) ELSE 0 END,
    status,
    CURRENT_TIMESTAMP()::TIMESTAMP_NTZ
FROM a;

-- ------------------------------------------------------------------ pharmacy claims
CREATE TABLE IF NOT EXISTS {ENV}_RAW.PHARMACY.RX_CLAIMS (
    RX_CLAIM_ID  VARCHAR,
    MEMBER_ID    VARCHAR,
    FILL_DATE    DATE,
    NDC          VARCHAR,
    DRUG_NAME    VARCHAR,
    DAYS_SUPPLY  NUMBER,
    QUANTITY     NUMBER,
    PAID_AMOUNT  NUMBER(12, 2),
    _LOADED_AT   TIMESTAMP_NTZ
);

INSERT OVERWRITE INTO {ENV}_RAW.PHARMACY.RX_CLAIMS
WITH g AS (
    SELECT SEQ4() AS n FROM TABLE(GENERATOR(ROWCOUNT => 15000))
), h AS (
    SELECT n,
           ABS(MOD(HASH(n, 'r1'), 1000000007)) AS h1,
           ABS(MOD(HASH(n, 'r2'), 1000000007)) AS h2,
           ABS(MOD(HASH(n, 'r3'), 1000000007)) AS h3
    FROM g
)
SELECT
    'RX' || LPAD(TO_VARCHAR(n + 1), 9, '0'),
    'M' || LPAD(TO_VARCHAR(MOD(h1, 5000) + 1), 7, '0'),
    DATEADD(day, -MOD(h3, 730), '2026-12-15'::DATE),
    ARRAY_CONSTRUCT('00093-7146', '00378-0208', '00071-0155', '00006-0749', '00173-0682', '59762-3304')[MOD(h2, 6)]::VARCHAR,
    ARRAY_CONSTRUCT('Metformin 500mg', 'Lisinopril 10mg', 'Atorvastatin 20mg', 'Sitagliptin 100mg', 'Albuterol inhaler', 'Sertraline 50mg')[MOD(h2, 6)]::VARCHAR,
    IFF(MOD(h3, 3) = 0, 90, 30),
    IFF(MOD(h3, 3) = 0, 90, 30),
    ROUND(5 + MOD(h1, 40000) / 100.0, 2),
    CURRENT_TIMESTAMP()::TIMESTAMP_NTZ
FROM h;
