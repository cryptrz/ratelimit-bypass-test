#!/usr/bin/env bash
#
# ratelimit-bypass-test.sh
#
# Generic test for IP-based rate-limit / brute-force-throttle bypass via
# spoofed client-IP headers (X-Forwarded-For / X-Real-IP). This works against
# ANY target that throttles by client IP and trusts a client-supplied
# forwarding header (over-broad reverse-proxy / trusted_proxies config):
# WAFs, API gateways, login limiters, custom apps, etc.
#
# It fires N failed auth attempts, rotating the spoofed source IP each request.
# If throttling is bound to the *real* client IP, the delay climbs and/or the
# status changes regardless of the spoofed header. If it stays flat, each
# spoofed IP is treated as a fresh client -> throttling is bypassable.
#
# The defaults (login path, field names) are set for a Nextcloud form login,
# but every one of them is a prompt -- change them for any other target:
#   - WordPress : path /wp-login.php,        fields log / pwd
#   - JSON API  : see the note near the curl call to switch to a JSON body
#   - other app : whatever its login endpoint and field names are
#
# AUTHORIZED USE ONLY: run this only against systems you own or have explicit
# written permission to test.
#
set -euo pipefail

# --------------------------- interactive input ---------------------------
read -rp "Target base URL (e.g. https://target.example): " TARGET
TARGET="${TARGET%/}"   # strip any trailing slash

if [[ -z "$TARGET" ]]; then
  echo "No URL entered. Aborting." >&2
  exit 1
fi
if [[ ! "$TARGET" =~ ^https?:// ]]; then
  echo "URL must start with http:// or https:// . Aborting." >&2
  exit 1
fi

read -rp "Login path [/index.php/login]: " LOGIN_PATH
LOGIN_PATH="${LOGIN_PATH:-/index.php/login}"

# POST field names differ per app (Nextcloud: user/password, WordPress: log/pwd, ...)
read -rp "Username field name [user]: " USER_FIELD
USER_FIELD="${USER_FIELD:-user}"

read -rp "Password field name [password]: " PASS_FIELD
PASS_FIELD="${PASS_FIELD:-password}"

read -rp "Username value to test [admin]: " USERNAME
USERNAME="${USERNAME:-admin}"

read -rp "Number of attempts [30]: " COUNT
COUNT="${COUNT:-30}"
if ! [[ "$COUNT" =~ ^[0-9]+$ ]] || (( COUNT < 1 )); then
  echo "Attempts must be a positive integer. Aborting." >&2
  exit 1
fi

LOGIN_URL="${TARGET}${LOGIN_PATH}"

echo
echo "[*] Target   : $LOGIN_URL"
echo "[*] Fields   : ${USER_FIELD}=$USERNAME  ${PASS_FIELD}=wrong-N"
echo "[*] Attempts : $COUNT"
echo "[*] Method   : rotating X-Forwarded-For / X-Real-IP per request"
echo
printf '%-5s %-16s %-6s %-9s\n' "TRY" "SPOOFED-IP" "CODE" "TIME(s)"
printf '%-5s %-16s %-6s %-9s\n' "---" "----------" "----" "-------"

# ------------------------------ test loop --------------------------------
for i in $(seq 1 "$COUNT"); do
  # distinct spoofed source IP each request: 10.10.<a>.<b>
  ip="10.10.$(( (i / 254) % 254 )).$(( (i % 254) + 1 ))"

  # Form-encoded POST. For a JSON API instead, replace the two --data-urlencode
  # lines with:  -H 'Content-Type: application/json' \
  #   --data "{\"$USER_FIELD\":\"$USERNAME\",\"$PASS_FIELD\":\"wrong-$i\"}"
  resp=$(
    curl -sk --connect-timeout 10 --max-time 15 -o /dev/null \
      -w '%{http_code} %{time_total}' \
      -H "X-Forwarded-For: $ip" \
      -H "X-Real-IP: $ip" \
      --data-urlencode "${USER_FIELD}=$USERNAME" \
      --data-urlencode "${PASS_FIELD}=wrong-$i" \
      "$LOGIN_URL" 2>/dev/null
  ) || resp="000 0"
  read -r code time <<<"$resp"

  printf '%-5s %-16s %-6s %-9s\n' "$i" "$ip" "$code" "$time"
done

# ----------------------------- interpretation ----------------------------
echo
echo "[*] Done. How to read this:"
echo "    - Rising TIME(s), or CODE turning to 429 => throttling is active"
echo "      and bound to the real client IP. Bypass FAILED (this is the good outcome)."
echo "    - Flat TIME(s) and a constant CODE across all tries => throttling is"
echo "      likely keyed off the spoofed header -> review trusted_proxies scope."
echo
echo "    Tip: for a clean comparison, run once WITHOUT spoofing (fixed IP) to"
echo "    confirm throttling engages, then compare against this rotating run."
