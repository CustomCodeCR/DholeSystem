#!/usr/bin/env bash
set -euo pipefail
project="$1"
env_file="$2"
case "$project" in dhole|dhole-staging) ;; *) exit 2;; esac
# Persistent monitoring requires a user service that survives runner logout.
if [[ "$(loginctl show-user "$(id -u)" -p Linger --value 2>/dev/null || true)" != yes ]]; then
  loginctl enable-linger "$(id -u)" || { echo "::error::Enable lingering for the runner account before deploying monitoring"; exit 1; }
fi
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
export DBUS_SESSION_BUS_ADDRESS="${DBUS_SESSION_BUS_ADDRESS:-unix:path=$XDG_RUNTIME_DIR/bus}"
systemctl --user show-environment >/dev/null
root="$HOME/.local/share/dhole-monitoring/$project"
mkdir -p "$root/public" "$HOME/.config/systemd/user"
chmod 700 "$root"
chmod 755 "$root/public"
install -m 700 "$(dirname "$0")/monitor.py" "$root/monitor.py"
python3 - "$project" "$env_file" "$root" <<'PY'
import json, os, sys, uuid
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
          "courierOrigin":origin(values.get("COURIER_WEB_MONITOR_ORIGIN","https://courier.logisticacastrofallas.com" if prod else "")),
          "fennecOrigin":origin(values.get("FENNEC_HOST","") if prod else values.get("DHOLE_MONITOR_FENNEC_ORIGIN","")),
          "userIds":users,"emails":emails,"redisContainer":values.get("DHOLE_MONITOR_REDIS_CONTAINER",""),
          "snapshotDir":str(root/"public")}
path=root/"config.json"
with os.fdopen(os.open(path,os.O_WRONLY|os.O_CREAT|os.O_TRUNC,0o600),"w") as f:
    os.fchmod(f.fileno(),0o600);json.dump(config,f)
PY
# Use the existing runner account; no privileged Docker socket is exposed to the web.
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
export DBUS_SESSION_BUS_ADDRESS="${DBUS_SESSION_BUS_ADDRESS:-unix:path=$XDG_RUNTIME_DIR/bus}"
systemctl --user show-environment >/dev/null
[[ "$(loginctl show-user "$(id -u)" -p Linger --value)" == yes ]] || { echo "::error::Persistent user systemd requires lingering for the runner account"; exit 1; }
unit="dhole-monitor-$project"
cat > "$HOME/.config/systemd/user/$unit.service" <<EOF
[Unit]
Description=Dhole independent monitoring ($project)
[Service]
Type=oneshot
UMask=0077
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
systemctl --user start "$unit.service"
test -s "$root/public/status.json"
python3 - "$root/public/status.json" "$project" <<'PY'
import json,sys,datetime
p=json.load(open(sys.argv[1])); now=datetime.datetime.now(datetime.timezone.utc)
assert p["environment"]==sys.argv[2] and 0<=(now-datetime.datetime.fromisoformat(p["checkedAt"])).total_seconds()<120
assert len(p["checks"])==37, len(p["checks"])
print("Verified fresh isolated monitoring snapshot with",len(p["checks"]),"components")
PY
systemctl --user is-active "$unit.timer"
