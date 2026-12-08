#!/usr/bin/env bash
# Deploys the latest main on the VPS: pull, rebuild what changed, restart, check health, and roll back to the
# previous version if the new one doesn't come up. Cleans old images and build cache so the disk doesn't fill.
# Installed as /usr/local/bin/likha-update by install.sh. GitHub Actions runs it on every push (deploy-vps.yml).
set -euo pipefail
[ -f /etc/likha.conf ] || { echo "Run install.sh first."; exit 1; }
. /etc/likha.conf                           # LIKHA_DIR (the folder you installed into), LIKHA_MODE (caddy | nginx), LIKHA_SUPABASE (cloud | self)
DIR="$LIKHA_DIR"
ENV_FILE="$DIR/deploy/vps/.env"
COMPOSE=(docker compose -f "$DIR/deploy/vps/docker-compose.yml" --env-file "$ENV_FILE")
if [ "${LIKHA_MODE:-caddy}" = nginx ]; then COMPOSE+=(-f "$DIR/deploy/vps/behind-nginx.yml"); else COMPOSE+=(--profile caddy); fi
SELF=0; [ "${LIKHA_SUPABASE:-cloud}" = self ] && SELF=1
[ "$SELF" = 1 ] && [ "${LIKHA_MODE:-caddy}" = caddy ] && COMPOSE+=(-f "$DIR/deploy/vps/self-hosted.yml")
exec 9>/var/lock/likha-update.lock; flock -n 9 || { echo "An update is already running."; exit 0; }

cd "$DIR"
before=$(git rev-parse HEAD)
git fetch -q origin main
git reset -q --hard origin/main            # deploy/vps/.env is git-ignored, so settings survive
after=$(git rev-parse HEAD)
echo "Deploying ${after:0:7} (was ${before:0:7}): $(git log -1 --format=%s | cut -c1-70)"

if [ "$SELF" = 1 ]; then
  # Supabase on this server: new schema parts, functions and jobs first, so the new app finds them.
  bash "$DIR/deploy/vps/supabase/stack.sh" update
  install -m 0755 "$DIR/deploy/vps/supabase/backup.sh" /usr/local/bin/likha-backup
  install -m 0755 "$DIR/deploy/vps/supabase/restore.sh" /usr/local/bin/likha-restore
fi
# Disk: a build needs room. Clear old build cache first if under 5 GB free, and stop if still under 2 GB.
free_gb() { df -BG --output=avail / | tail -1 | tr -dc 0-9; }
if [ "$(free_gb)" -lt 5 ]; then docker builder prune -af >/dev/null 2>&1 || true; docker image prune -af >/dev/null 2>&1 || true; fi
if [ "$(free_gb)" -lt 2 ]; then
  echo "FAIL only $(free_gb) GB free on disk. Not deploying. Free space (old backups, logs), then run likha-update again."
  git reset -q --hard "$before"; exit 1
fi

set -a; . "$ENV_FILE"; set +a
urls=("https://$SITE_DOMAIN/open" "https://$ADMIN_DOMAIN/login" "https://$KUNDLI_DOMAIN/health")
[ "$SELF" = 1 ] && urls+=("https://$API_DOMAIN/auth/v1/health?apikey=$SUPABASE_ANON_KEY")
healthy() {
  local bad=0
  for url in "${urls[@]}"; do
    for _ in $(seq 1 24); do curl -fsS -o /dev/null "$url" && break; sleep 5; done
    if curl -fsS -o /dev/null "$url"; then echo "ok   ${url%%\?*}"; else echo "FAIL ${url%%\?*}"; bad=1; fi
  done
  return $bad
}

fail=0
if ! "${COMPOSE[@]}" up -d --build --remove-orphans || ! healthy; then
  fail=1
  if [ "$before" != "$after" ]; then
    echo "New version ${after:0:7} failed. Rolling back to ${before:0:7}."
    git reset -q --hard "$before"
    if "${COMPOSE[@]}" up -d --build --remove-orphans && healthy; then echo "Rolled back: ${before:0:7} is live again. Fix ${after:0:7} and push."
    else echo "Rollback also failed. Check: docker compose logs (see deploy/vps/README.md)."; fi
    # The next push resets to origin/main again; only the database parts (self mode) are not undone.
  fi
fi
docker image prune -f >/dev/null 2>&1 || true
docker builder prune -f --filter until=72h >/dev/null 2>&1 || true
# Real domain? Tell search engines the site changed (IndexNow; Bing feeds ChatGPT search and Copilot).
case "$SITE_DOMAIN" in *sslip.io|*nip.io) ;; *)
  if [ "$fail" = 0 ]; then
    site="https://$SITE_DOMAIN"; key=$(curl -fsS "$site/indexnow.txt" 2>/dev/null || true)
    urls=$(curl -fsS "$site/sitemap.xml" 2>/dev/null | grep -o '<loc>[^<]*' | sed 's/<loc>//' || true)
    if [ -n "$key" ] && [ -n "$urls" ]; then
      body=$(printf '%s\n' "$urls" | python3 -c 'import json,sys; u=[l.strip() for l in sys.stdin if l.strip()]; print(json.dumps({"host":sys.argv[1],"key":sys.argv[2],"keyLocation":sys.argv[3],"urlList":u[:10000]}))' "$SITE_DOMAIN" "$key" "$site/indexnow.txt")
      code=$(curl -s -o /dev/null -w '%{http_code}' -X POST https://api.indexnow.org/indexnow -H 'content-type: application/json; charset=utf-8' -d "$body" || true)
      echo "IndexNow: $(printf '%s\n' "$urls" | wc -l) URLs, HTTP $code"
    fi
  fi;;
esac
exit $fail
