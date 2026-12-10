#!/usr/bin/env bash
# Installs (or upgrades in place) the Gitville database into the Oracle container.
#   ./db/install.sh           create/update schemas, tables, packages; start the simulator job
#   ./db/install.sh --reset   drop all Gitville schemas first (deletes all data)
set -euo pipefail

DB_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(dirname "$DB_DIR")"
[[ -f "$ROOT_DIR/.env" ]] || { echo "Missing $ROOT_DIR/.env (copy .env.example)"; exit 1; }
set -a; source "$ROOT_DIR/.env"; set +a

: "${ORACLE_CONTAINER:?}" "${ORACLE_PDB:=FREEPDB1}" "${GV_CITY_PASSWORD:?}" "${GV_BANK_PASSWORD:?}"
: "${SIM_INTERVAL_MINUTES:=5}" "${SIM_EVENTS_PER_TICK:=1}"

SQLPLUS_SETTINGS="whenever sqlerror exit failure rollback
set define off
set sqlblanklines on
set feedback off
set serveroutput on"

run_sysdba() {  # files...
  { echo "$SQLPLUS_SETTINGS"
    echo "set define on"; echo "set verify off"
    echo "define pdb=$ORACLE_PDB"
    echo "define city_pw=$GV_CITY_PASSWORD"
    echo "define bank_pw=$GV_BANK_PASSWORD"
    cat "$@"
    echo "exit"
  } | docker exec -i "$ORACLE_CONTAINER" sqlplus -s -L / as sysdba
}

run_as() {  # user password files...   (ends by failing on any compilation error in the schema)
  local user=$1 pw=$2; shift 2
  { echo "$SQLPLUS_SETTINGS"
    echo "connect $user/\"$pw\"@//localhost:1521/$ORACLE_PDB"
    cat "$@"
    [[ "${CHECK_ERRORS:-1}" == 1 ]] && cat "$DB_DIR/common/check_errors.sql"
    echo "exit"
  } | docker exec -i "$ORACLE_CONTAINER" sqlplus -s -L /nolog
}

if [[ "${1:-}" == "--reset" ]]; then
  echo "== Dropping Gitville schemas"
  run_sysdba "$DB_DIR/admin/drop_users.sql"
fi

echo "== Users";        run_sysdba "$DB_DIR/admin/create_users.sql"
echo "== City tables";  CHECK_ERRORS=0 run_as GV_CITY "$GV_CITY_PASSWORD" "$DB_DIR"/city/01_tables.sql
echo "== Bank";         run_as GV_BANK "$GV_BANK_PASSWORD" \
  "$DB_DIR"/bank/01_tables.sql "$DB_DIR"/bank/02_bank_err.pks \
  "$DB_DIR"/bank/03_bank_account_pkg.pks "$DB_DIR"/bank/04_bank_txn_pkg.pks \
  "$DB_DIR"/bank/03_bank_account_pkg.pkb "$DB_DIR"/bank/04_bank_txn_pkg.pkb \
  "$DB_DIR"/bank/05_views.sql "$DB_DIR"/bank/06_grants.sql
echo "== City engine";  run_as GV_CITY "$GV_CITY_PASSWORD" \
  "$DB_DIR"/city/03_city_util_pkg.pks "$DB_DIR"/city/04_city_actions_pkg.pks \
  "$DB_DIR"/city/05_bank_actions_pkg.pks "$DB_DIR"/city/06_city_sim_pkg.pks \
  "$DB_DIR"/city/03_city_util_pkg.pkb "$DB_DIR"/city/04_city_actions_pkg.pkb \
  "$DB_DIR"/city/05_bank_actions_pkg.pkb "$DB_DIR"/city/06_city_sim_pkg.pkb \
  "$DB_DIR"/city/07_views.sql
echo "== Simulator job (every $SIM_INTERVAL_MINUTES min, $SIM_EVENTS_PER_TICK event(s) per run)"
run_as GV_CITY "$GV_CITY_PASSWORD" <(echo "begin city_sim_pkg.start_job($SIM_INTERVAL_MINUTES, $SIM_EVENTS_PER_TICK); end;"; echo "/")
echo "Done."
