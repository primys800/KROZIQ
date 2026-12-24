#!/usr/bin/env bash
# One-time installation of local PostgreSQL logical backups.
# No remote upload, no SSH permission changes, no database restart.
set -euo pipefail
umask 077
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
[[ $(id -u) == 0 ]] || { echo "Run as root."; exit 1; }
[[ -d /opt/supabase/docker ]] || { echo "Supabase directory not found."; exit 1; }
cd /opt/supabase/docker
docker compose config --services | grep -qx db
for path in /usr/local/sbin/kroziq-postgres-backup /etc/systemd/system/kroziq-postgres-backup.service /etc/systemd/system/kroziq-postgres-backup.timer; do
  [[ ! -e "$path" ]] || { echo "Existing backup configuration: inspect before overwriting."; exit 1; }
done
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cat > "$work/backup" <<'BACKUP'
#!/usr/bin/env bash
set -euo pipefail
umask 077
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
export LC_ALL=C
dir=/var/backups/kroziq-postgres
install -d -o root -g root -m 0700 "$dir"
exec 9>"$dir/.lock"
flock -n 9 || { echo "BACKUP_ALREADY_RUNNING"; exit 1; }
# Keep at least 5 GiB free before starting. Cap individual dump at 4 GiB.
available=$(df -Pk "$dir" | awk 'NR==2 {print $4}')
[[ "$available" =~ ^[0-9]+$ ]] && (( available >= 5242880 )) || { echo "BACKUP_LOW_DISK"; exit 1; }
stamp=$(date -u +%Y%m%dT%H%M%SZ)
file="$dir/kroziq-postgres-$stamp.dump"
tmp=$(mktemp "$dir/.partial.XXXXXXXX")
trap 'rm -f "$tmp"' EXIT
cd /opt/supabase/docker
if ! (ulimit -f 4194304; timeout 20m docker compose exec -T db sh -ec 'export PGPASSWORD="$POSTGRES_PASSWORD"; exec pg_dump -U postgres -d "${POSTGRES_DB:-postgres}" --format=custom' > "$tmp" 2>/dev/null); then
  echo "BACKUP_DUMP_FAILED"
  exit 1
fi
if [[ ! -s "$tmp" ]] || ! timeout 3m docker compose exec -T db pg_restore --list < "$tmp" >/dev/null 2>&1; then
  echo "BACKUP_ARCHIVE_CHECK_FAILED"
  exit 1
fi
chmod 0600 "$tmp"
mv -T "$tmp" "$file"
sha256sum "$file" > "$file.sha256"
chmod 0600 "$file.sha256"
# Remove only this service's old archives, after a successful new backup.
find "$dir" -maxdepth 1 -type f \( -name 'kroziq-postgres-*.dump' -o -name 'kroziq-postgres-*.dump.sha256' \) -mtime +14 -delete
echo "KROZIQ_POSTGRES_BACKUP_OK"
BACKUP
cat > "$work/kroziq-postgres-backup.service" <<'SERVICE'
[Unit]
Description=KROZIQ local PostgreSQL logical backup
Requires=docker.service
After=docker.service
[Service]
Type=oneshot
User=root
UMask=0077
ExecStart=/usr/local/sbin/kroziq-postgres-backup
TimeoutStartSec=25min
SERVICE
cat > "$work/kroziq-postgres-backup.timer" <<'TIMER'
[Unit]
Description=Daily KROZIQ PostgreSQL backup
[Timer]
OnCalendar=*-*-* 02:20:00 UTC
Persistent=true
RandomizedDelaySec=5min
[Install]
WantedBy=timers.target
TIMER
bash -n "$work/backup"
install -o root -g root -m 0700 "$work/backup" /usr/local/sbin/kroziq-postgres-backup
install -o root -g root -m 0644 "$work/kroziq-postgres-backup.service" /etc/systemd/system/kroziq-postgres-backup.service
install -o root -g root -m 0644 "$work/kroziq-postgres-backup.timer" /etc/systemd/system/kroziq-postgres-backup.timer
systemctl daemon-reload
if ! systemctl start kroziq-postgres-backup.service; then
  echo "Initial backup failed. Timer not enabled. Inspect journal locally."
  exit 1
fi
systemctl enable --now kroziq-postgres-backup.timer
echo "KROZIQ_BACKUP_SETUP_OK"
