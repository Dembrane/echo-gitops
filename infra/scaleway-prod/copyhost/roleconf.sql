ALTER ROLE grafana_obs SET statement_timeout = '30s';
ALTER ROLE grafana_obs SET default_transaction_read_only = on;
ALTER ROLE grafana_obs SET search_path = obs;
ALTER ROLE grafana_obs SET jit = off;
ALTER ROLE agent_reader SET default_transaction_read_only = on;
ALTER ROLE agent_reader SET statement_timeout = '20s';
