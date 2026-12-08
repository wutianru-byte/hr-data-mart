-- =============================================================================
-- 01_setup.sql  -  one-time Snowflake setup for the HR Data Mart
-- Safe to re-run (IF NOT EXISTS everywhere).
-- Run in Snowsight > Workspaces as ACCOUNTADMIN.
-- =============================================================================
USE ROLE ACCOUNTADMIN;

-- Compute: smallest size, suspends after 60s idle
CREATE WAREHOUSE IF NOT EXISTS HR_WH
  WAREHOUSE_SIZE = 'XSMALL' AUTO_SUSPEND = 60
  AUTO_RESUME = TRUE INITIALLY_SUSPENDED = TRUE;

-- Spend guard for the trial: suspend at 90% of 20 credits
CREATE RESOURCE MONITOR IF NOT EXISTS HR_RM
  WITH CREDIT_QUOTA = 20
  TRIGGERS ON 90 PERCENT DO SUSPEND;
ALTER WAREHOUSE HR_WH SET RESOURCE_MONITOR = HR_RM;

USE WAREHOUSE HR_WH;

-- Database and layers
CREATE DATABASE IF NOT EXISTS HR_DW;
CREATE SCHEMA IF NOT EXISTS HR_DW.RAW;        -- source tables, loaded as-is
CREATE SCHEMA IF NOT EXISTS HR_DW.ANALYTICS;  -- dbt output

USE SCHEMA HR_DW.RAW;

-- CSV format: header row, empty string -> NULL
CREATE FILE FORMAT IF NOT EXISTS CSV_FF
  TYPE = CSV
  SKIP_HEADER = 1
  FIELD_OPTIONALLY_ENCLOSED_BY = '"'
  EMPTY_FIELD_AS_NULL = TRUE
  NULL_IF = ('', 'NULL');

-- Internal stage that holds the uploaded CSVs (baseline/ and update/ folders)
CREATE STAGE IF NOT EXISTS SRC_STAGE
  FILE_FORMAT = CSV_FF
  DIRECTORY = (ENABLE = TRUE);

-- -----------------------------------------------------------------------------
-- RAW tables. Column names and types mirror the original course source
-- (dates are TEXT on purpose - staging converts them).
-- _SOURCE_FILE / _LOADED_AT are load metadata added by COPY.
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS BUSINESSUNIT (
  BUSINESSUNITID       NUMBER,
  BUSINESS_UNIT_NAME   VARCHAR,
  _SOURCE_FILE         VARCHAR,
  _LOADED_AT           TIMESTAMP_LTZ
);

CREATE TABLE IF NOT EXISTS TITLE (
  TITLEID              VARCHAR,
  TITLE_NAME           VARCHAR,
  _SOURCE_FILE         VARCHAR,
  _LOADED_AT           TIMESTAMP_LTZ
);

CREATE TABLE IF NOT EXISTS CONSULTANT (
  CONSULTANTID         VARCHAR,
  BUSINESSUNITID       NUMBER,
  FIRST_NAME           VARCHAR,
  LAST_NAME            VARCHAR,
  EMAIL                VARCHAR,
  CONTACT              VARCHAR,
  HIRE_YEAR            NUMBER,
  LAST_UPDATE          VARCHAR,
  _SOURCE_FILE         VARCHAR,
  _LOADED_AT           TIMESTAMP_LTZ
);

CREATE TABLE IF NOT EXISTS CONSULTANTTITLEHISTORY (
  RECORDID             NUMBER,
  CONSULTANTID         VARCHAR,
  TITLEID              VARCHAR,
  START_DATE           VARCHAR,
  EVENT_TYPE           VARCHAR,
  SALARY               NUMBER(12,2),
  LAST_UPDATE          VARCHAR,
  _SOURCE_FILE         VARCHAR,
  _LOADED_AT           TIMESTAMP_LTZ
);

CREATE TABLE IF NOT EXISTS NON_BILLABLE_HOURS (
  CONSULTANTID           VARCHAR,
  DATE                   VARCHAR,
  BILLABLE_HOURS         NUMBER(8,1),
  TABLE_NONBILLABLEHOURS NUMBER(8,1),
  YEARMONTH              NUMBER,
  _SOURCE_FILE           VARCHAR,
  _LOADED_AT             TIMESTAMP_LTZ
);

CREATE TABLE IF NOT EXISTS PAYROLL (
  RECORDID             NUMBER,
  CONSULTANTID         VARCHAR,
  AMOUNT               NUMBER(12,2),
  PAYMENT_DATE         VARCHAR,
  _SOURCE_FILE         VARCHAR,
  _LOADED_AT           TIMESTAMP_LTZ
);

SHOW TABLES IN SCHEMA HR_DW.RAW;
