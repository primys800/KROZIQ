#!/usr/bin/env bash
# Initial transfer of source history and autonomous local monitoring.
# No production database writes, SSH key changes or service restarts.
set -euo pipefail
umask 077
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
[[ $(id -u) == 0 ]] || { echo RUN_AS_ROOT; exit 1; }
command -v git >/dev/null || { echo GIT_REQUIRED; exit 1; }
id kroziq-ops >/dev/null
test -x /usr/local/bin/kroziq-ssh-check
base=/srv/kroziq-local
repo="$base/KROZIQ.git"
for path in "$base" /usr/local/sbin/kroziq-local-health /etc/systemd/system/kroziq-local-health.service /etc/systemd/system/kroziq-local-health.timer; do
  [[ ! -e "$path" && ! -L "$path" ]] || { echo EXISTING_LOCAL_SETUP_INSPECT_FIRST; exit 1; }
done
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# Source history only; no Actions secrets, artifacts or release binaries.
# Keep original repository untouched and require the known tested history.
git clone --mirror https://github.com/primys800/KROZIQ.git "$work/repo.git"
git --git-dir="$work/repo.git" fsck --full --no-dangling
git --git-dir="$work/repo.git" merge-base --is-ancestor f1cd489957e94cc36c8a4410e4462aa05e870de3 refs/heads/main
# Disable implicit upstream fetch/push. Preserve local branches and tags.
git --git-dir="$work/repo.git" config --remove-section remote.origin
git --git-dir="$work/repo.git" symbolic-ref HEAD refs/heads/main
install -d -o root -g root -m 0700 "$base"
mv "$work/repo.git" "$repo"
cat > "$work/health" <<'HEALTH'
#!/usr/bin/env bash
set -euo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
result=$(timeout 25s /usr/sbin/runuser -u kroziq-ops -- /usr/bin/env SSH_ORIGINAL_COMMAND=health /usr/local/bin/kroziq-ssh-check)
printf '%s\n' "$result"
mapfile -t a <<< "$result"
[[ ${#a[@]} -eq 6 && "${a[0]}" == KROZIQ_HEALTH_V1 &&
   "${a[1]}" =~ ^DISK=(ok|warning)$ &&
   "${a[2]}" =~ ^MEMORY=(ok|warning)$ &&
   "${a[3]}" =~ ^LOAD=(ok|warning)$ &&
   "${a[4]}" == DOCKER=active &&
   "${a[5]}" == SUPABASE=containers-running ]] || exit 1
systemctl is-enabled --quiet kroziq-postgres-backup.timer
systemctl is-active --quiet kroziq-postgres-backup.timer
echo KROZIQ_LOCAL_HEALTH_OK
HEALTH
cat > "$work/service" <<'SERVICE'
[Unit]
Description=KROZIQ local server health check
[Service]
Type=oneshot
User=root
UMask=0077
ExecStart=/usr/local/sbin/kroziq-local-health
TimeoutStartSec=45s
SERVICE
cat > "$work/timer" <<'TIMER'
[Unit]
Description=Autonomous KROZIQ local health check
[Timer]
OnCalendar=*:0/15
Persistent=true
[Install]
WantedBy=timers.target
TIMER
bash -n "$work/health"
install -o root -g root -m 0700 "$work/health" /usr/local/sbin/kroziq-local-health
install -o root -g root -m 0644 "$work/service" /etc/systemd/system/kroziq-local-health.service
install -o root -g root -m 0644 "$work/timer" /etc/systemd/system/kroziq-local-health.timer
systemctl daemon-reload
systemctl enable --now kroziq-local-health.timer
if systemctl start kroziq-local-health.service; then
  echo KROZIQ_LOCAL_HEALTH_TEST_OK
else
  echo KROZIQ_LOCAL_HEALTH_REQUIRES_REVIEW
fi
printf 'LOCAL_SOURCE_COMMIT='
git --git-dir="$repo" rev-parse refs/heads/main
echo KROZIQ_LOCAL_REPO_READY
echo KROZIQ_LOCAL_MONITOR_ENABLED
