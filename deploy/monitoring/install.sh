#!/usr/bin/env bash
set -euo pipefail
project="$1"
env_file="$2"
case "$project" in dhole|dhole-staging) ;; *) exit 2;; esac
# Runner accounts share the same Docker daemon but may have different homes.
# Initialize only the dedicated persistent directory with the existing docker group.
root="/opt/dhole/monitoring/$project"
gid="$(stat -c '%g' /var/run/docker.sock)"
id -G | tr ' ' '\n' | grep -Fxq "$gid" || { echo "::error::Runner lacks the Docker socket group"; exit 1; }
docker run --rm --pull never --network none --read-only --cap-drop ALL --cap-add CHOWN --cap-add FOWNER --cap-add DAC_OVERRIDE \
  -v /opt/dhole/monitoring:/monitoring:z alpine:3.20 sh -ec '
    project="$1"; gid="$2"
    chgrp "$gid" /monitoring
    chmod 2770 /monitoring
    mkdir -p "/monitoring/$project/public"
    chgrp "$gid" "/monitoring/$project" "/monitoring/$project/public"
    chmod 2770 "/monitoring/$project"
    chmod 2775 "/monitoring/$project/public"
  ' sh "$project" "$gid"
umask 0007
install -m 750 "$(dirname "$0")/monitor.py" "$root/monitor.py"
python3 - "$project" "$env_file" "$root" <<'PY'
import json, os, sys, uuid, tempfile
from pathlib import Path
from urllib.parse import urlsplit
project, source, root = sys.argv[1:]
root = Path(root)
values = {}
for line in Path(source).read_text().splitlines():
    if "=" in line and not line.lstrip().startswith("#"):
        k,v = line.split("=",1)
        values[k.strip()] = v.strip().strip("'\"")
def origin(value):
    if not value: return ""
    if "://" not in value: value="https://"+value
    u=urlsplit(value)
    if u.scheme not in ("https","http") or not u.hostname or u.username or u.password or u.path not in ("","/") or u.query or u.fragment:
        raise ValueError("Invalid monitoring origin")
    return value.rstrip("/")
prod = project == "dhole"
users = [str(uuid.UUID(v.strip())) for v in values.get("DHOLE_MONITOR_ALERT_USER_IDS","").split(",") if v.strip()]
emails = [v.strip() for v in values.get("DHOLE_MONITOR_ALERT_EMAILS","").split(",") if v.strip()]
if any("@" not in e or any(c in e for c in "\r\n") for e in emails): raise ValueError("Invalid monitor email")
config = {"project":project,
          "apiOrigin":origin("https://api.logisticacastrofallas.com" if prod else "https://dhole-api.customcodecr.com"),
          "erpOrigin":origin("https://sistema.logisticacastrofallas.com" if prod else "https://dhole.customcodecr.com"),
          "courierOrigin":origin((values.get("COURIER_WEB_MONITOR_ORIGIN") or "https://courier.logisticacastrofallas.com") if prod else "https://courier.logisticacastrofallas.com"),
          "pangolinOrigin":origin((values.get("DHOLE_MONITOR_PANGOLIN_ORIGIN") or "https://logisticacastrofallas.com") if prod else "https://logisticacastrofallas.com"),
          "userIds":users,"emails":emails,"redisContainer":values.get("DHOLE_MONITOR_REDIS_CONTAINER",""),
          "snapshotDir":str(root/"public")}
path=root/"config.json"
with tempfile.NamedTemporaryFile(mode="w",dir=root,delete=False) as f:
    os.fchmod(f.fileno(),0o660);json.dump(config,f)
    f.flush();os.fsync(f.fileno());tmp=f.name
os.replace(tmp,path)
PY
# A persistent user manager is preferred. Service-only runner accounts may
# lack a user bus, so use their existing crond service without escalating permissions.
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
export DBUS_SESSION_BUS_ADDRESS="${DBUS_SESSION_BUS_ADDRESS:-unix:path=$XDG_RUNTIME_DIR/bus}"
unit="dhole-monitor-$project"
if [[ "$(loginctl show-user "$(id -u)" -p Linger --value 2>/dev/null || true)" == yes ]] && systemctl --user show-environment >/dev/null 2>&1; then
  mkdir -p "$HOME/.config/systemd/user"
  cat > "$HOME/.config/systemd/user/$unit.service" <<EOF
[Unit]
Description=Dhole independent monitoring ($project)
[Service]
Type=oneshot
UMask=0007
ExecStart=/usr/bin/python3 "$root/monitor.py" "$root/config.json"
TimeoutStartSec=120
EOF
  cat > "$HOME/.config/systemd/user/$unit.timer" <<EOF
[Unit]
Description=Dhole monitoring timer ($project)
[Timer]
OnBootSec=15s
OnUnitInactiveSec=30s
AccuracySec=1s
Persistent=true
[Install]
WantedBy=timers.target
EOF
  systemctl --user daemon-reload
  systemctl --user enable --now "$unit.timer"
  systemctl --user is-active "$unit.timer"
  scheduler=systemd
elif command -v crontab >/dev/null && systemctl is-active --quiet crond; then
  old="$(mktemp)"; err="$(mktemp)"; new="$(mktemp)"
  trap 'rm -f "$old" "$err" "$new"' EXIT
  if ! LC_ALL=C crontab -l > "$old" 2>"$err"; then
    grep -qi 'no crontab' "$err" || { echo "::error::Unable to read existing crontab; refusing to replace it"; exit 1; }
    : > "$old"
  fi
  # Only replace our own entries; all other scheduled jobs remain untouched.
  grep -vF "# $unit" "$old" > "$new" || true
  printf '* * * * * umask 007; PATH=/usr/local/bin:/usr/bin:/bin /usr/bin/timeout 115 /usr/bin/python3 %s/monitor.py %s/config.json >/dev/null 2>&1 # %s\n' "$root" "$root" "$unit" >> "$new"
  printf '* * * * * sleep 30; umask 007; PATH=/usr/local/bin:/usr/bin:/bin /usr/bin/timeout 115 /usr/bin/python3 %s/monitor.py %s/config.json >/dev/null 2>&1 # %s\n' "$root" "$root" "$unit" >> "$new"
  crontab "$new"
  test "$(crontab -l | grep -Fc "# $unit")" = 2
  scheduler=cron
else
  echo "::error::No persistent user systemd or active crond available for observer"
  exit 1
fi
/usr/bin/python3 "$root/monitor.py" "$root/config.json"
python3 - "$root/public/status.json" "$project" <<'PY'
import json,sys,datetime
p=json.load(open(sys.argv[1])); now=datetime.datetime.now(datetime.timezone.utc)
assert p["environment"]==sys.argv[2] and 0<=(now-datetime.datetime.fromisoformat(p["checkedAt"])).total_seconds()<120
assert len(p["checks"])==39, len(p["checks"])
assert {"integrations", "integrations-workers"} <= p["checks"].keys()
assert p["subscriptionAvailable"], "Observer cannot reach this environment's Redis subscriptions"
print("Verified fresh isolated monitoring snapshot with",len(p["checks"]),"components and Redis access")
PY
echo "Persistent monitoring scheduler: $scheduler"
