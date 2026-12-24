#!/usr/bin/env bash
# Read-only VPS preflight. No install, credentials, network changes or dump.
set -euo pipefail
echo "=== KROZIQ VPS preflight ==="
. /etc/os-release
printf 'OS: %s\n' "${PRETTY_NAME:-unknown}"
printf 'Architecture: %s\n' "$(uname -m)"
printf 'Online CPU cores: %s\n' "$(getconf _NPROCESSORS_ONLN)"
awk '/^MemTotal:|^MemAvailable:|^SwapTotal:/ {print}' /proc/meminfo
df -h /
if command -v lsblk >/dev/null; then lsblk -o NAME,SIZE,TYPE,ROTA,MOUNTPOINTS; fi
if command -v systemd-detect-virt >/dev/null; then systemd-detect-virt || true; fi
if command -v docker >/dev/null; then
  docker --version
  docker compose version || true
else echo "Docker: not installed"; fi
echo "Listening ports (local only, no credential output):"
if command -v ss >/dev/null; then ss -lnt | awk 'NR==1 || NR<=20'; fi
cpu=$(getconf _NPROCESSORS_ONLN)
ram=$(awk '/^MemTotal:/ {print int($2/1024)}' /proc/meminfo)
disk=$(df -Pk / | awk 'NR==2 {print int($4/1024/1024)}')
if (( cpu < 2 || ram < 3600 || disk < 35 )); then
  echo "WARNING: below planning minimum (2 vCPU, about 4 GB RAM, 35 GiB free)."
else
  echo "Basic resource check OK; capacity and network still need testing."
fi
