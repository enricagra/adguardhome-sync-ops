#!/usr/bin/env bash
set -e

ADG_USER="${ADG_USER:-<ADGUARD_USERNAME>}"
ADG_PASS="${ADG_PASS:-<ADGUARD_PASSWORD>}"
ORIGIN_URL="${ORIGIN_URL:-http://192.168.88.3:80}"
REPLICA_URL="${REPLICA_URL:-http://192.168.88.33:80}"
SYNC_URL="${SYNC_URL:-http://192.168.88.60:8080}"

PRI_DNS_IP="${PRI_DNS_IP:-192.168.88.3}"
SEC_DNS_IP="${SEC_DNS_IP:-192.168.88.33}"
DNS_PORT="${DNS_PORT:-5353}"

LOG_FILE="${LOG_FILE:-/var/log/adg-ops.log}"
CRON_EXPR="${CRON_EXPR:-30 3 * * *}"

EXPECTED_HOSTS=(
  "home-chatai.internal=192.168.88.11"
  "home-cache.internal=192.168.88.35"
  "home-router.internal=192.168.88.1"
)

if [[ -f /etc/default/adg-ops ]]; then
  source /etc/default/adg-ops
fi

log() {
  echo "$(date '+%Y-%m-%d %H:%M:%S') $*" | tee -a "$LOG_FILE"
}

cmd_sync() {
  log "[SYNC] Triggering sync at ${SYNC_URL}/api/sync"
  code=$(curl -s -o /dev/null -w "%{http_code}" -m 20 -X POST "${SYNC_URL}/api/sync" || true)
  log "[SYNC] HTTP status: ${code}"
}

cmd_update() {
  for base in "${ORIGIN_URL}" "${REPLICA_URL}"; do
    url="${base%:80}"
    info=$(curl -fsS -m 10 -u "${ADG_USER}:${ADG_PASS}" "${url}/control/version.json" 2>&1 || true)
    if [[ -z "$info" || "$info" != *"new_version"* ]]; then
      log "[UPDATE] WARN ${url}: cannot read version.json"
      continue
    fi

    new_ver=$(echo "$info" | python3 -c "import sys, json; d=json.load(sys.stdin); print(d.get('new_version') or '')")
    can_upd=$(echo "$info" | python3 -c "import sys, json; d=json.load(sys.stdin); print(d.get('can_autoupdate', False))")

    if [[ -n "$new_ver" && "$can_upd" == "True" ]]; then
      log "[UPDATE] Updating ${url} to ${new_ver}"
      curl -fsS -m 15 -u "${ADG_USER}:${ADG_PASS}" -X POST "${url}/control/update" >/dev/null
      sleep 20
      log "[UPDATE] Done on ${url}"
    else
      log "[UPDATE] OK ${url}: no update (new_version='${new_ver}', can_autoupdate=${can_upd})"
    fi
  done
}

cmd_audit() {
  mismatches=0
  total=${#EXPECTED_HOSTS[@]}

  for item in "${EXPECTED_HOSTS[@]}"; do
    domain="${item%%=*}"
    expected="${item##*=}"

    pri=$(dig @"${PRI_DNS_IP}" -p "${DNS_PORT}" "$domain" +short +time=2 +tries=1 | head -n 1 || true)
    sec=$(dig @"${SEC_DNS_IP}" -p "${DNS_PORT}" "$domain" +short +time=2 +tries=1 | head -n 1 || true)
    pri="${pri:-NO_ANSWER}"
    sec="${sec:-NO_ANSWER}"

    if [[ "$pri" == "$expected" && "$sec" == "$expected" ]]; then
      status="OK"
    else
      status="FAIL"
      mismatches=$((mismatches + 1))
    fi

    log "[AUDIT] [${status}] ${domain} -> expected=${expected} | pri=${pri} | sec=${sec}"
  done

  log "[AUDIT] Summary: $((total - mismatches))/${total} OK, ${mismatches} mismatch(es)"
}

cmd_install_cron() {
  script_path="$(readlink -f "$0")"
  cron_line="${CRON_EXPR} ${script_path} all"
  (crontab -l 2>/dev/null | grep -vF "$script_path" || true; echo "$cron_line") | crontab -
  log "[CRON] Installed: ${cron_line}"
}

case "${1:-}" in
  sync)         cmd_sync ;;
  update)       cmd_update ;;
  audit)        cmd_audit ;;
  all)          cmd_update; cmd_sync; cmd_audit ;;
  install-cron) cmd_install_cron ;;
  logs)         tail -n 30 "$LOG_FILE" 2>/dev/null || echo "No log file yet" ;;
  *)            echo "Gamitin: $0 {sync|update|audit|all|install-cron|logs}"; exit 1 ;;
esac
