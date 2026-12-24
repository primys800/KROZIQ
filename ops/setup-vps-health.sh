#!/usr/bin/env bash
# Install fixed read-only commands for the existing restricted SSH key.
set -euo pipefail
umask 077
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
[[ $(id -u) == 0 ]] || { echo "Run as root."; exit 1; }
id kroziq-ops >/dev/null
test -f /home/kroziq-ops/.ssh/authorized_keys
grep -qF 'restrict,command="/usr/local/bin/kroziq-ssh-check"' /home/kroziq-ops/.ssh/authorized_keys
test -x /usr/local/bin/kroziq-ssh-check
test -x /usr/bin/sudo
test -x /usr/sbin/visudo
test -x /usr/bin/docker
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cat > "$work/docker-health" <<'DOCKER'
#!/bin/sh
set -eu
[ "$#" -eq 0 ] || exit 126
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
# Only a local, read-only Docker listing. Never return names, logs or env.
if ! rows=$(/usr/bin/timeout 10 /usr/bin/env -i PATH=/usr/bin:/bin /usr/bin/docker --host unix:///var/run/docker.sock ps -a --filter 'name=^/supabase-' --format '{{.State}} {{.Status}}' 2>/dev/null); then
  printf '%s\n' 'SUPABASE=unknown'
  exit 0
fi
printf '%s\n' "$rows" | /usr/bin/awk '
NF { total++; if ($1 != "running" || /unhealthy|health: starting/) bad++ }
END {
  if (!total) print "SUPABASE=not-detected";
  else if (bad) print "SUPABASE=degraded";
  else print "SUPABASE=containers-running";
}'
DOCKER
cat > "$work/dispatcher" <<'DISPATCH'
#!/bin/sh
set -eu
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
export LC_ALL=C
case "$SSH_ORIGINAL_COMMAND" in
  check) printf '%s\n' KROZIQ_SSH_OK ;;
  health)
    printf '%s\n' KROZIQ_HEALTH_V1
    /usr/bin/df -P / | /usr/bin/awk 'NR==2 {p=$5+0; print "DISK=" (p>=90?"critical":p>=80?"warning":"ok")}'
    /usr/bin/awk '/^MemTotal:/ {t=$2} /^MemAvailable:/ {a=$2} END {if(t>0) {p=100*(t-a)/t; print "MEMORY=" (p>=90?"critical":p>=80?"warning":"ok")} else print "MEMORY=unknown"}' /proc/meminfo
    /usr/bin/awk -v cores="$(/usr/bin/nproc)" '{print "LOAD=" ($1>=2*cores?"critical":$1>=cores?"warning":"ok")}' /proc/loadavg
    if /usr/bin/systemctl is-active --quiet docker; then
      printf '%s\n' DOCKER=active
    else
      printf '%s\n' DOCKER=inactive
    fi
    /usr/bin/sudo -n /usr/local/sbin/kroziq-docker-health 2>/dev/null || printf '%s\n' SUPABASE=unknown
    ;;
  *) exit 126 ;;
esac
DISPATCH
printf '%s\n' 'kroziq-ops ALL=(root) NOPASSWD: /usr/local/sbin/kroziq-docker-health ""' > "$work/sudoers"
chmod 0440 "$work/sudoers"
/usr/sbin/visudo -cf "$work/sudoers" >/dev/null
/bin/sh -n "$work/docker-health"
/bin/sh -n "$work/dispatcher"
# Existing connectivity command remains supported. No daemon restart needed.
install -o root -g root -m 0755 "$work/docker-health" /usr/local/sbin/kroziq-docker-health
install -o root -g root -m 0440 "$work/sudoers" /etc/sudoers.d/kroziq-docker-health
install -o root -g root -m 0755 "$work/dispatcher" /usr/local/bin/kroziq-ssh-check.new
mv -f /usr/local/bin/kroziq-ssh-check.new /usr/local/bin/kroziq-ssh-check
/usr/sbin/runuser -u kroziq-ops -- /usr/bin/env SSH_ORIGINAL_COMMAND=health /usr/local/bin/kroziq-ssh-check
printf '%s\n' 'KROZIQ_HEALTH_SETUP_OK'
