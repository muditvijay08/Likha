#!/usr/bin/env bash
# Runs every database test file on a fresh copy of the schema. Exits 1 on any "FAIL |" line or psql ERROR.
# Uses the usual PG* variables (PGHOST, PGPORT, PGUSER, PGPASSWORD). Usage: deploy/ci/db-tests.sh [file pattern]
set -uo pipefail
cd "$(dirname "$0")/../.."
cat supabase/schema/parts/*.sql > supabase/schema/likha_schema.sql
P=(psql -X -q -v ON_ERROR_STOP=0)
"${P[@]}" -d postgres -c "drop database if exists likha_tpl" -c "create database likha_tpl" >/dev/null
if ! "${P[@]}" -d likha_tpl -v ON_ERROR_STOP=1 -f supabase/test/00_supabase_stub.sql -f supabase/schema/likha_schema.sql -f supabase/schema/guna_lookup.sql > /tmp/likha_schema.log 2>&1; then
  echo "Schema failed to load:"; grep -m5 -i error /tmp/likha_schema.log; exit 1
fi
total=0; bad=0
for f in supabase/test/${1:-[1-9A-F]}*.sql; do
  "${P[@]}" -d postgres -c "drop database if exists likha_t" -c "create database likha_t template likha_tpl" >/dev/null
  out=$("${P[@]}" -d likha_t -f "$f" 2>&1)
  p=$(grep -c "PASS |" <<<"$out"); fl=$(grep -c "FAIL |" <<<"$out"); er=$(grep -c "ERROR:" <<<"$out")
  total=$((total + p))
  if [ "$fl" != 0 ] || [ "$er" != 0 ]; then
    bad=1; echo "$(basename "$f"): $p pass, $fl fail, $er errors"; grep -E "FAIL \||ERROR:" <<<"$out" | head -10
  else echo "ok   $(basename "$f") ($p)"; fi
done
"${P[@]}" -d postgres -c "drop database if exists likha_t" -c "drop database if exists likha_tpl" >/dev/null
echo "Total checks passed: $total"
exit $bad
