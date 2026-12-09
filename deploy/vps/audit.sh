#!/usr/bin/env bash
# Read-only health and security check of the Likha server. Changes nothing.
#   sudo bash /srv/likha/deploy/vps/audit.sh
# Each line starts with ok, WARN or FAIL. Paste the whole output to whoever is helping you; it holds no keys.
set -uo pipefail
DIR="$(cd "$(dirname "$0")/../.." && pwd)"
ENV_FILE="$DIR/deploy/vps/.env"
[ "$(id -u)" = 0 ] || { echo "Run with sudo: sudo bash $0"; exit 1; }
ok()   { printf 'ok    %s\n' "$*"; }
warn() { printf 'WARN  %s\n' "$*"; }
fail() { printf 'FAIL  %s\n' "$*"; }
sec()  { printf '\n== %s\n' "$*"; }
get()  { grep -E "^$1=" "$ENV_FILE" 2>/dev/null | head -1 | cut -d= -f2- | tr -d '"'"'"; }

sec "System"
. /etc/os-release 2>/dev/null; ok "$PRETTY_NAME, kernel $(uname -r), up $(uptime -p | sed 's/up //')"
mem=$(free -m | awk '/Mem:/{print $2" MB total, "$7" MB free"}'); ok "Memory: $mem"
sw=$(free -m | awk '/Swap:/{print $2}'); [ "${sw:-0}" -gt 0 ] && ok "Swap: $sw MB" || warn "No swap: a memory spike during a build can kill the site. Add 2 GB swap."
d=$(df -BG --output=avail,pcent / | tail -1); free_gb=$(echo "$d" | awk '{print $1}' | tr -dc 0-9); used=$(echo "$d" | awk '{print $2}')
if [ "$free_gb" -lt 3 ]; then fail "Disk: only ${free_gb} GB free ($used used)"; elif [ "$free_gb" -lt 8 ]; then warn "Disk: ${free_gb} GB free ($used used)"; else ok "Disk: ${free_gb} GB free ($used used)"; fi
load=$(cut -d' ' -f1-3 /proc/loadavg); ok "Load: $load on $(nproc) CPUs"
if [ -f /var/run/reboot-required ]; then warn "A reboot is waiting to finish security updates: sudo reboot (site is down ~1 min)"; else ok "No reboot pending"; fi
up=$(apt list --upgradable 2>/dev/null | grep -c security || true); [ "$up" -gt 0 ] && warn "$up security updates waiting: sudo apt update && sudo apt upgrade" || ok "No security updates waiting"
if dpkg -l unattended-upgrades 2>/dev/null | grep -q ^ii && grep -qs '"1"' /etc/apt/apt.conf.d/20auto-upgrades; then ok "Automatic security updates on"; else warn "Automatic security updates off: sudo apt install unattended-upgrades && sudo dpkg-reconfigure -plow unattended-upgrades"; fi
tz=$(timedatectl show -p NTPSynchronized --value 2>/dev/null); [ "$tz" = yes ] && ok "Clock synced" || warn "Clock not synced (OTP and SSL depend on it)"

sec "Sign-in (SSH)"
sshd_val() { sshd -T 2>/dev/null | awk -v k="$1" '$1==k{print $2; exit}'; }
[ "$(sshd_val permitrootlogin)" = no ] && ok "Root can't sign in over SSH" || warn "Root can sign in over SSH ($(sshd_val permitrootlogin)): set PermitRootLogin no"
if [ "$(sshd_val passwordauthentication)" = no ]; then ok "Passwords can't be used over SSH (keys only)"; else warn "SSH accepts passwords: add your SSH key, then set PasswordAuthentication no"; fi
if systemctl is-active --quiet fail2ban 2>/dev/null; then ok "fail2ban is blocking repeated wrong passwords"; else warn "fail2ban not running: sudo apt install fail2ban (blocks password guessing)"; fi
fails=$(journalctl -u ssh -u sshd --since "24 hours ago" 2>/dev/null | grep -c "Failed password" || true); [ "$fails" -gt 50 ] && warn "$fails failed SSH password attempts in 24 h (bots guessing)" || ok "$fails failed SSH password attempts in 24 h"
users=$(awk -F: '$3>=1000 && $7 !~ /(nologin|false)$/ {print $1}' /etc/passwd | tr '\n' ' '); ok "Accounts with a shell: $users"
sudoers=$(getent group sudo | cut -d: -f4); ok "sudo group: ${sudoers:-none}"

sec "Firewall and open ports"
if ufw status 2>/dev/null | grep -q "Status: active"; then ok "Firewall on: $(ufw status | awk '/ALLOW/ && !/v6/ {print $1}' | sort -u | tr '\n' ' ')"; else fail "Firewall (ufw) is off"; fi
ports=$(ss -tlnH 2>/dev/null | awk '{print $4}' | grep -vE '^(127\.|\[::1\]|localhost)' | sed 's/.*://' | sort -un | tr '\n' ' ')
ok "Listening to the internet on ports: $ports"
for p in $ports; do case "$p" in 22|80|443) ;; 21) warn "Port 21 (FTP) is open: FTP sends passwords unencrypted. Use SFTP (port 22) and turn FTP off if no site needs it";; *) warn "Port $p is open to all: check it should be (database, admin tools and Docker ports should not be)";; esac; done

sec "Who is blocked (Supabase must reach this server: kundli engine, Cupid links)"
if command -v iptables >/dev/null; then
  rej=$(iptables -S 2>/dev/null | grep -cE -- '-j (REJECT|DROP)' || true); ok "iptables: $rej block rules (ufw's own included)"
  iptables -S 2>/dev/null | grep -E -- '-j (REJECT|DROP)' | head -10 | sed 's/^/      rule: /'
  iptables -S 2>/dev/null | grep -qiE 'geoip|xt_geoip|country' && warn "A country (geo) block is in the firewall: Supabase's servers may be outside it"
fi
if command -v nft >/dev/null; then n=$(nft list ruleset 2>/dev/null | grep -cE '\b(drop|reject)\b' || true); ok "nftables: $n drop/reject rules"; fi
if command -v fail2ban-client >/dev/null; then
  for j in $(fail2ban-client status 2>/dev/null | sed -n 's/.*Jail list:\s*//p' | tr ',' ' '); do
    b=$(fail2ban-client status "$j" 2>/dev/null | sed -n 's/.*Banned IP list:\s*//p'); [ -n "$b" ] && warn "fail2ban $j has banned: $b" || ok "fail2ban $j: nobody banned"
  done
fi
command -v cscli >/dev/null && { d=$(cscli decisions list -o raw 2>/dev/null | tail -n +2 | wc -l); [ "$d" -gt 0 ] && warn "CrowdSec is blocking $d addresses (cscli decisions list)" || ok "CrowdSec: no blocks"; }
for svc in csf firewalld; do systemctl is-active --quiet "$svc" 2>/dev/null && warn "$svc firewall is running as well as ufw: check it allows ports 80 and 443 from anywhere"; done
hits=$(journalctl -k --since "24 hours ago" 2>/dev/null | grep -c "UFW BLOCK.*DPT=443" || true); [ "$hits" -gt 0 ] && warn "The firewall blocked $hits connections to port 443 in 24 h: sudo ufw allow 443/tcp" || ok "No blocked connections to port 443 in the kernel log"
echo "      If all of this is ok but Supabase still can't connect, the block is in your hosting provider's panel"
echo "      (network firewall, DDoS protection or 'India only' setting): allow ports 80 and 443 from anywhere."

sec "Likha containers"
if command -v docker >/dev/null; then
  docker ps -a --format '{{.Names}}|{{.Status}}' | while IFS='|' read -r n s; do
    case "$s" in Up*unhealthy*) fail "$n: $s";; Up*) ok "$n: $s";; *) fail "$n: $s";; esac; done
  r=$(docker ps --format '{{.Names}} {{.RunningFor}}' | head -1); ok "Docker $(docker version --format '{{.Server.Version}}' 2>/dev/null)"
  restarts=$(docker ps -q | xargs -r docker inspect --format '{{.Name}} {{.RestartCount}}' | awk '$2>3{print $1"("$2")"}' | tr '\n' ' ')
  [ -n "$restarts" ] && warn "Containers restarting a lot: $restarts (check: docker logs <name>)" || ok "No container keeps restarting"
  for c in $(docker ps --format '{{.Names}}'); do
    errs=$(docker logs --since 24h "$c" 2>&1 | grep -ciE ' error|exception|traceback|unhandled' || true)
    [ "$errs" -gt 20 ] && warn "$c: $errs error lines in its log in 24 h (docker logs --since 24h $c)"
  done
  dimg=$(docker system df --format '{{.Type}} {{.Size}} {{.Reclaimable}}' 2>/dev/null | tr '\n' ';'); ok "Docker disk: $dimg"
else fail "Docker is not installed"; fi

sec "Code"
cd "$DIR" 2>/dev/null && {
  ok "Running commit $(git rev-parse --short HEAD) from $(git log -1 --format=%cd --date=relative)"
  git fetch -q origin main 2>/dev/null && { behind=$(git rev-list --count HEAD..origin/main); [ "$behind" = 0 ] && ok "Up to date with GitHub" || warn "$behind new commits on GitHub not deployed: sudo likha-update"; }
  [ -z "$(git status --porcelain --untracked-files=no)" ] && ok "No local edits to the code" || warn "Files changed on the server by hand: $(git status --porcelain --untracked-files=no | head -3 | tr '\n' ' ')"
  remote=$(git remote get-url origin | sed -E 's#https://[^@]+@#https://#'); ok "Pulls from $remote"
}

sec "Secrets file"
if [ -f "$ENV_FILE" ]; then
  perm=$(stat -c '%a %U' "$ENV_FILE"); case "$perm" in 600*|400*) ok "Settings file readable by its owner only ($perm)";; *) warn "Settings file permissions are $perm: sudo chmod 600 $ENV_FILE";; esac
  . /etc/likha.conf 2>/dev/null
  if [ "${LIKHA_SUPABASE:-cloud}" = self ]; then     # only a self-hosted database needs these on this server
    for k in SUPABASE_SERVICE_ROLE_KEY LIKHA_INTERNAL_SECRET; do v=$(get "$k"); [ -n "$v" ] && ok "$k is set (${#v} characters)" || warn "$k is empty"; done
    s=$(get LIKHA_INTERNAL_SECRET); [ "${#s}" -ge 32 ] || warn "LIKHA_INTERNAL_SECRET is shorter than 32 characters: workers will refuse it"
  else ok "Database on Supabase cloud: no server keys needed in this file"; fi
  git -C "$DIR" ls-files --error-unmatch deploy/vps/.env >/dev/null 2>&1 && fail "The settings file is in git: it must not be" || ok "Settings file is not in git"
else fail "No settings file at $ENV_FILE"; fi

sec "Websites from outside"
SITE=$(get SITE_DOMAIN); ADMIN=$(get ADMIN_DOMAIN); KUNDLI=$(get KUNDLI_DOMAIN)
for h in "$SITE" "$ADMIN" "$KUNDLI"; do
  [ -n "$h" ] || continue
  end=$(echo | timeout 10 openssl s_client -servername "$h" -connect "$h:443" 2>/dev/null | openssl x509 -noout -enddate 2>/dev/null | cut -d= -f2)
  if [ -n "$end" ]; then days=$(( ( $(date -d "$end" +%s) - $(date +%s) ) / 86400 )); [ "$days" -lt 14 ] && warn "$h certificate ends in $days days" || ok "$h certificate valid $days more days (renews by itself)"; else fail "$h: no HTTPS certificate answered"; fi
done
hdr() { curl -sSI --max-time 15 "https://$1$2" 2>/dev/null | tr -d '\r'; }
H=$(hdr "$SITE" /)
code=$(echo "$H" | awk 'NR==1{print $2}'); [ "${code:-0}" -lt 400 ] && ok "https://$SITE answers ($code)" || fail "https://$SITE answers $code"
for h in strict-transport-security x-content-type-options referrer-policy x-frame-options content-security-policy permissions-policy; do
  echo "$H" | grep -qi "^$h:" && ok "Site sends $h" || warn "Site doesn't send the $h header"
done
echo "$H" | grep -qi '^server:.*[0-9]' && warn "Site reveals its server version: $(echo "$H" | grep -i '^server:')" || ok "Server version hidden"
A=$(hdr "$ADMIN" /login); echo "$A" | grep -qi "^x-robots-tag:.*noindex" && ok "Admin is hidden from search engines" || warn "Admin doesn't send X-Robots-Tag: noindex"
echo "$A" | grep -qi "^x-frame-options\|frame-ancestors" && ok "Admin can't be framed by other sites" || warn "Admin can be put inside another site's frame (clickjacking)"
plain=$(curl -s -o /dev/null -w '%{http_code} %{redirect_url}' --max-time 10 "http://$SITE/"); case "$plain" in 30*https*) ok "http:// sends visitors to https://";; *) warn "http://$SITE answers '$plain' instead of redirecting to https";; esac
k=$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 "https://$KUNDLI/v1/chart" -X POST -H 'content-type: application/json' -d '{}'); case "$k" in 401|403) ok "Kundli engine refuses calls without the key ($k)";; *) warn "Kundli engine answered $k to a call without the key (expected 401/403)";; esac
for p in /.env /.git/config /deploy/vps/.env; do c=$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 "https://$SITE$p"); [ "$c" = 200 ] && fail "https://$SITE$p is downloadable" || ok "$p not exposed ($c)"; done

sec "Backups and logs"
ls /etc/cron.d 2>/dev/null | grep -qi backup && ok "A backup job is scheduled" || warn "No server backup job found (the database is backed up by Supabase; the server holds only code and the settings file: keep a copy of $ENV_FILE somewhere safe)"
jsize=$(journalctl --disk-usage 2>/dev/null | grep -oE '[0-9.]+[KMG]'); ok "System logs use ${jsize:-?}"
dl=$(docker info --format '{{.LoggingDriver}}' 2>/dev/null); lopt=$(grep -s max-size /etc/docker/daemon.json >/dev/null && echo capped || echo uncapped)
[ "$lopt" = capped ] && ok "Container logs are size-capped ($dl)" || warn "Container logs have no size cap: they can fill the disk over months (add max-size to /etc/docker/daemon.json)"

printf '\nDone. Nothing was changed.\n'
