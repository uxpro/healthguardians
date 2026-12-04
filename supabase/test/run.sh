#!/usr/bin/env bash
# Tests supabase/hg_events.sql on a copy of the production schema built by the Fluffy Bytes test suite.
#   PGHOST=/var/tmp/fbpg PGPORT=54329 supabase/test/run.sh <path to the uxpro/fluffybyteswebsite clone>
# Needs a throwaway local Postgres (the Fluffy Bytes db/test/run.sh drops and recreates fb_test_*).
set -euo pipefail
fb="${1:?path to the fluffybyteswebsite clone}"
here="$(cd "$(dirname "$0")/.." && pwd)"
export PGUSER="${PGUSER:-postgres}"
psqlq() { psql -X -q -v ON_ERROR_STOP=1 -d fb_test_prod "$@"; }
bash "$fb/db/test/run.sh" > /dev/null
psqlq -f "$here/hg_events.sql"
psqlq -f "$here/hg_events.sql"          # running it again changes nothing
psqlq -o /dev/null -f "$here/test/hg_events_test.sql"
echo "== hg_events: tests passed"
