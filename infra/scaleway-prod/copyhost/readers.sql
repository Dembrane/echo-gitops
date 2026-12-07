-- Grafana's and sam's read-only logins. Created here in SQL, not through the provider: a login
-- the provider creates cannot be given read-only mode and time limits. Run by post.sh with
-- -v grafana_pw=... -v agent_pw=...
\set ON_ERROR_STOP on
DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = $q$readonly$q$) THEN CREATE ROLE readonly NOLOGIN; END IF; END $$;
DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = $q$grafana_obs$q$) THEN CREATE ROLE grafana_obs LOGIN; END IF; END $$;
DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = $q$agent_reader$q$) THEN CREATE ROLE agent_reader LOGIN; END IF; END $$;
ALTER ROLE grafana_obs PASSWORD :'grafana_pw';
ALTER ROLE agent_reader PASSWORD :'agent_pw';
GRANT CONNECT ON DATABASE dembrane TO grafana_obs, agent_reader;
