-- =============================================================================
-- 05_powerbi_access.sql  -  read-only service user for Power BI (key-pair auth)
--
-- Why: the human login uses MFA, which the Power BI Snowflake connector cannot
-- complete. A SERVICE user cannot log in with a password at all; it
-- authenticates with an RSA key pair, and its role can only READ the mart.
--
-- Before running: generate the key pair on your own computer (see README),
-- then paste the PUBLIC key body (no BEGIN/END lines) into step 3.
-- Never commit the private key.
-- =============================================================================
USE ROLE ACCOUNTADMIN;

-- 1. Read-only role: can query ANALYTICS, nothing else
CREATE ROLE IF NOT EXISTS PBI_READER;
GRANT USAGE  ON WAREHOUSE HR_WH                         TO ROLE PBI_READER;
GRANT USAGE  ON DATABASE  HR_DW                         TO ROLE PBI_READER;
GRANT USAGE  ON SCHEMA    HR_DW.ANALYTICS               TO ROLE PBI_READER;
GRANT SELECT ON ALL TABLES    IN SCHEMA HR_DW.ANALYTICS TO ROLE PBI_READER;
-- dbt re-creates the tables on every build; future grants keep access working
GRANT SELECT ON FUTURE TABLES IN SCHEMA HR_DW.ANALYTICS TO ROLE PBI_READER;

-- 2. Service user (TYPE = SERVICE: no password, no MFA, key-pair only)
CREATE USER IF NOT EXISTS PBI_SVC
  TYPE = SERVICE
  DEFAULT_ROLE = PBI_READER
  DEFAULT_WAREHOUSE = HR_WH
  DEFAULT_NAMESPACE = HR_DW.ANALYTICS
  COMMENT = 'Power BI read-only service user (key-pair auth)';
GRANT ROLE PBI_READER TO USER PBI_SVC;

-- 3. Attach the public key (paste the body between the quotes, one line)
ALTER USER PBI_SVC SET RSA_PUBLIC_KEY = 'PASTE_PUBLIC_KEY_HERE';

-- 4. Check: RSA_PUBLIC_KEY_FP should now show a SHA256 fingerprint
DESC USER PBI_SVC;
