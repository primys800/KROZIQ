#!/usr/bin/env bash
# Separate restricted SSH identity for administrative operations.
# Existing kroziq-ops and its key remain unchanged.
set -euo pipefail
umask 077
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
[[ $(id -u) == 0 ]] || { echo "Run as root."; exit 1; }
user=kroziq-admin
key=/root/kroziq-admin-github-key
helper=/usr/local/sbin/kroziq-admin-action
dispatcher=/usr/local/bin/kroziq-admin-ssh
policy=/etc/sudoers.d/kroziq-admin-actions
if id "$user" >/dev/null 2>&1; then echo "Admin account already exists; inspect rather than overwrite."; exit 1; fi
for path in "$key" "$key.pub" "$helper" "$dispatcher" "$policy" /home/kroziq-admin; do
  [[ ! -e "$path" && ! -L "$path" ]] || { echo "Existing admin setup; inspect rather than overwrite."; exit 1; }
done
for path in /usr/bin/docker /usr/bin/sudo /usr/sbin/visudo /usr/bin/flock; do
  [[ -x "$path" ]] || { echo "Missing required program."; exit 1; }
done
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cat > "$work/action" <<'ACTION'
#!/usr/bin/env bash
set -euo pipefail
umask 077
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
export LC_ALL=C
[[ $(id -u) == 0 && $# -eq 1 ]] || exit 126
case "$1" in
  check) echo KROZIQ_ADMIN_OK; exit 0 ;;
  backup|restart-auth|restart-rest|restart-kong|restart-storage|restart-realtime) ;;
  *) exit 126 ;;
esac
exec 9>/run/lock/kroziq-admin-action.lock
flock -n 9 || { echo ADMIN_BUSY; exit 1; }
if [[ "$1" == backup ]]; then
  [[ -x /usr/local/sbin/kroziq-postgres-backup ]] || { echo BACKUP_NOT_CONFIGURED; exit 1; }
  if /usr/bin/systemctl start kroziq-postgres-backup.service >/dev/null 2>&1; then
    echo BACKUP_OK
  else
    echo BACKUP_FAILED; exit 1
  fi
  exit 0
fi
service="${1#restart-}"
docker_local() { /usr/bin/env -i PATH=/usr/bin:/bin /usr/bin/docker --host unix:///var/run/docker.sock "$@"; }
# Only existing containers belonging to the intended compose installation.
if ! ids=$(docker_local ps -a --filter 'label=com.docker.compose.project.working_dir=/opt/supabase/docker' --filter "label=com.docker.compose.service=$service" --format '{{.ID}}' 2>/dev/null); then
  echo CONTAINER_LOOKUP_FAILED; exit 1
fi
[[ "$ids" =~ ^[0-9a-f]{12,64}$ ]] || { echo CONTAINER_NOT_UNIQUE_OR_NOT_FOUND; exit 1; }
if /usr/bin/timeout 90s /usr/bin/env -i PATH=/usr/bin:/bin /usr/bin/docker --host unix:///var/run/docker.sock restart --time 20 "$ids" >/dev/null 2>&1; then
  echo RESTART_OK
else
  echo RESTART_FAILED; exit 1
fi
ACTION
cat > "$work/dispatcher" <<'DISPATCH'
#!/bin/sh
set -eu
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
case "${SSH_ORIGINAL_COMMAND:-}" in
  check|backup|restart-auth|restart-rest|restart-kong|restart-storage|restart-realtime)
    exec /usr/bin/sudo -n /usr/local/sbin/kroziq-admin-action "$SSH_ORIGINAL_COMMAND"
    ;;
  *) exit 126 ;;
esac
DISPATCH
cat > "$work/policy" <<'POLICY'
kroziq-admin ALL=(root) NOPASSWD: /usr/local/sbin/kroziq-admin-action check, /usr/local/sbin/kroziq-admin-action backup, /usr/local/sbin/kroziq-admin-action restart-auth, /usr/local/sbin/kroziq-admin-action restart-rest, /usr/local/sbin/kroziq-admin-action restart-kong, /usr/local/sbin/kroziq-admin-action restart-storage, /usr/local/sbin/kroziq-admin-action restart-realtime
POLICY
chmod 0440 "$work/policy"
/usr/sbin/visudo -cf "$work/policy" >/dev/null
bash -n "$work/action"
/bin/sh -n "$work/dispatcher"
useradd --create-home --user-group --shell /bin/sh "$user"
ssh-keygen -q -t ed25519 -N '' -C kroziq-admin-github-actions -f "$key"
chown root:root "/home/$user"
chmod 0755 "/home/$user"
install -d -o root -g root -m 0755 "/home/$user/.ssh"
printf 'restrict,command="%s" %s\n' "$dispatcher" "$(cat "$key.pub")" > "$work/authorized_keys"
install -o root -g root -m 0644 "$work/authorized_keys" "/home/$user/.ssh/authorized_keys"
install -o root -g root -m 0755 "$work/action" "$helper"
install -o root -g root -m 0755 "$work/dispatcher" "$dispatcher"
install -o root -g root -m 0440 "$work/policy" "$policy"
/usr/sbin/runuser -u "$user" -- /usr/bin/env SSH_ORIGINAL_COMMAND=check "$dispatcher"
echo KROZIQ_ADMIN_SETUP_OK
echo "Add the private key to GitHub secret VPS_ADMIN_SSH_KEY; do not share it in chat."
echo "Read locally: cat $key"
