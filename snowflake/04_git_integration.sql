-- =============================================================================
-- 04_git_integration.sql  -  let Snowsight Workspaces read this GitHub repo
-- One-time setup. The repo is public, so no secret is needed; a workspace
-- connected to a public repo can pull but not push.
-- =============================================================================
USE ROLE ACCOUNTADMIN;

CREATE API INTEGRATION IF NOT EXISTS GITHUB_API_INTEGRATION
  API_PROVIDER = git_https_api
  API_ALLOWED_PREFIXES = ('https://github.com/wutianru-byte')
  ENABLED = TRUE;

SHOW API INTEGRATIONS LIKE 'GITHUB_API_INTEGRATION';

-- Next, in Snowsight:
--   Projects > Workspaces > (workspace menu) From Git repository
--   Repository URL : https://github.com/wutianru-byte/hr-data-mart
--   API integration: GITHUB_API_INTEGRATION
--   Authentication : Public repository
-- Open the dbt/ folder, choose profile "dev", and run Build.
