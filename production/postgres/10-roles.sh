#!/bin/sh
set -eu

HOOKRELAY_DB_RUNTIME_PASSWORD="$(cat /run/secrets/db_runtime_password)"
HOOKRELAY_DB_MIGRATION_PASSWORD="$(cat /run/secrets/db_migration_password)"
HOOKRELAY_DB_BACKUP_PASSWORD="$(cat /run/secrets/db_backup_password)"
export HOOKRELAY_DB_RUNTIME_PASSWORD HOOKRELAY_DB_MIGRATION_PASSWORD HOOKRELAY_DB_BACKUP_PASSWORD

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname postgres <<'SQL'
\getenv runtime_password HOOKRELAY_DB_RUNTIME_PASSWORD
\getenv migration_password HOOKRELAY_DB_MIGRATION_PASSWORD
\getenv backup_password HOOKRELAY_DB_BACKUP_PASSWORD
CREATE ROLE hookrelay_app LOGIN PASSWORD :'runtime_password';
CREATE ROLE hookrelay_migrate LOGIN PASSWORD :'migration_password';
CREATE ROLE hookrelay_backup LOGIN PASSWORD :'backup_password';
CREATE DATABASE hookrelay_production OWNER hookrelay_migrate;
REVOKE ALL ON DATABASE hookrelay_production FROM PUBLIC;
GRANT CONNECT ON DATABASE hookrelay_production TO hookrelay_app;
GRANT CONNECT ON DATABASE hookrelay_production TO hookrelay_backup;
\connect hookrelay_production
REVOKE ALL ON SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO hookrelay_app;
GRANT USAGE ON SCHEMA public TO hookrelay_backup;
ALTER DEFAULT PRIVILEGES FOR ROLE hookrelay_migrate IN SCHEMA public
  GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO hookrelay_app;
ALTER DEFAULT PRIVILEGES FOR ROLE hookrelay_migrate IN SCHEMA public
  GRANT USAGE, SELECT ON SEQUENCES TO hookrelay_app;
ALTER DEFAULT PRIVILEGES FOR ROLE hookrelay_migrate IN SCHEMA public
  GRANT SELECT ON TABLES TO hookrelay_backup;
ALTER DEFAULT PRIVILEGES FOR ROLE hookrelay_migrate IN SCHEMA public
  GRANT SELECT ON SEQUENCES TO hookrelay_backup;
SQL
