#!/usr/bin/env bash
# Install only the existing independent monitor, never compose up/restart or infrastructure.
set -euo pipefail
umask 077
test "$GITHUB_REPOSITORY" = CustomCodeCR/DholeSystem
case "$GITHUB_REF_NAME" in
  develop) project=dhole-staging; env_file=/opt/dhole/.env.staging ;;
  master) project=dhole; env_file=/opt/dhole/.env ;;
  *) echo "Unexpected observer deployment branch" >&2; exit 2 ;;
esac
test -r "$env_file"
root="/opt/dhole/monitoring/$project"
# Share the existing exclusive deployment lock on the same host account.
mkdir -p "$HOME/.local/state/dhole-deploy-locks"
exec 9>"$HOME/.local/state/dhole-deploy-locks/host-infrastructure.lock"
flock -x -w 120 9
mapfile -t ids < <(docker ps -q --filter "label=com.docker.compose.project=$project" --filter "label=com.docker.compose.service=api-gateway")
test "${#ids[@]}" -eq 1
gateway="${ids[0]}"
mount="$(docker inspect --format '{{range .Mounts}}{{if eq .Destination "/run/dhole-monitoring"}}{{.Source}}|{{.RW}}{{end}}{{end}}' "$gateway")"
test "$mount" = "$root/public|false" || { echo "Gateway snapshot mount missing or not read-only; refusing unrelated container changes" >&2; exit 1; }
# The installer uses an existing Alpine image only; no unrelated image pulls.
docker image inspect alpine:3.20 >/dev/null
started="$(date +%s)"
bash deploy/monitoring/install.sh "$project" "$env_file"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
# Require two distinct fresh snapshots delivered through the actual Gateway mount.
first=0
for attempt in $(seq 1 36); do
  if docker cp "$gateway:/run/dhole-monitoring/status.json" "$tmp/status.json" 2>/dev/null; then
    observed="$(python3 - "$tmp/status.json" "$project" "$started" <<'PY'
import collections, datetime, json, sys, time
try:
    with open(sys.argv[1]) as f:
        p=json.load(f)
    stamp=int(datetime.datetime.fromisoformat(p["checkedAt"]).timestamp())
    checks=p["checks"]
    workers=[c for k,c in checks.items() if k.endswith("-workers")]
    assert p["environment"]==sys.argv[2] and p["schemaVersion"]==1
    assert int(sys.argv[3])<=stamp and 0<=time.time()-stamp<120
    assert len(checks)==39 and len(workers)==17 and p["subscriptionAvailable"] is True
    assert {"integrations", "integrations-workers"} <= checks.keys()
    assert "pangolin-web" in checks and "fennec-web" not in checks
    assert all(c.get("reason")!="observer_unavailable" for c in workers)
    print(stamp)
    print("Verified Gateway snapshot; workers:",dict(collections.Counter(c["status"] for c in workers)),file=sys.stderr)
    print("Alert channels configured:",p.get("notificationConfigured",False),"; pending notifications:",p.get("pendingNotifications"),file=sys.stderr)
except (OSError,ValueError,KeyError,TypeError,AssertionError):
    sys.exit(1)
PY
)" || observed=0
    if [[ "$observed" -gt 0 ]]; then
      if [[ "$first" -eq 0 ]]; then first="$observed"
      elif [[ "$observed" -gt "$first" ]]; then
        echo "Persistent observer verified: two fresh isolated snapshots delivered to Gateway, with Redis subscriptions"
        exit 0
      fi
    fi
  fi
  sleep 5
done
echo "Persistent observer or Gateway snapshot could not be verified" >&2
exit 1
