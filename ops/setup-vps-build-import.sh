#!/usr/bin/env bash
# Enable a one-time, narrowly scoped transfer of Android build credentials.
set -euo pipefail
umask 077
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
[[ $(id -u) == 0 ]] || { echo RUN_AS_ROOT; exit 1; }
id kroziq-admin >/dev/null
id kroziq-build >/dev/null
test -x /usr/lib/jvm/java-17-openjdk-amd64/bin/keytool
test -x /srv/kroziq-build/android-sdk/build-tools/34.0.0/apksigner
test -d /srv/kroziq-local/KROZIQ.git
test -f /usr/local/bin/kroziq-admin-ssh
for f in /etc/kroziq-build /usr/local/sbin/kroziq-import-build-config /etc/sudoers.d/kroziq-import-build-config; do
  [[ ! -e "$f" && ! -L "$f" ]] || { echo EXISTING_CONFIGURATION_INSPECT_FIRST; exit 1; }
done
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cat > "$work/import" <<'PY'
#!/usr/bin/python3
import base64, fcntl, grp, hashlib, json, os, pathlib, re, shutil, subprocess, sys, tempfile

def main():
    if os.geteuid() != 0 or len(sys.argv) != 1:
        raise ValueError()
    root = pathlib.Path("/etc/kroziq-build")
    lock = os.open(root / ".import-lock", os.O_CREAT | os.O_WRONLY | os.O_NOFOLLOW, 0o600)
    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    dest = root / "credentials"
    if dest.exists():
        print("BUILD_CONFIG_ALREADY_IMPORTED")
        return
    raw = sys.stdin.buffer.read(1048577)
    if len(raw) > 1048576:
        raise ValueError()
    obj = json.loads(raw)
    if set(obj) != {"signing", "firebase", "publishable"}:
        raise ValueError()
    password, sep, b64 = obj["signing"].partition(":")
    if not sep or not re.fullmatch("[0-9a-f]{48}", password):
        raise ValueError()
    key = base64.b64decode(b64, validate=True)
    if not 100 < len(key) < 65536:
        raise ValueError()
    firebase = json.loads(obj["firebase"])
    project = firebase["project_info"]
    clients = [c for c in firebase["client"] if c["client_info"]["android_client_info"]["package_name"] == "com.kroziq.game"]
    if project["project_id"] != "kroziq" or str(project["project_number"]) != "662437716131" or len(clients) != 1:
        raise ValueError()
    if not re.fullmatch(r"sb_publishable_[A-Za-z0-9_-]{10,}", obj["publishable"]):
        raise ValueError()
    tmp = pathlib.Path(tempfile.mkdtemp(dir=root, prefix=".import-"))
    try:
        (tmp / "test.p12").write_bytes(key)
        env = {"PATH": "/usr/bin:/bin", "KEY_PASS": password, "LC_ALL": "C"}
        result = subprocess.run(
            ["/usr/lib/jvm/java-17-openjdk-amd64/bin/keytool", "-exportcert", "-keystore", str(tmp / "test.p12"), "-storepass:env", "KEY_PASS", "-alias", "kroziq-test"],
            env=env, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=20, check=True)
        if hashlib.sha256(result.stdout).hexdigest() != "1ac219e564fc5bfe62b7d3ae0d4dd16ffb737129264a8eb5332628e1139f6036":
            raise ValueError()
        (tmp / "test-password").write_text(password)
        (tmp / "firebase.json").write_text(json.dumps(firebase))
        (tmp / "publishable-key").write_text(obj["publishable"])
        group = grp.getgrnam("kroziq-build").gr_gid
        for p in tmp.iterdir():
            os.chown(p, 0, group)
            p.chmod(0o640)
        os.chown(tmp, 0, group)
        tmp.chmod(0o750)
        os.rename(tmp, dest)
    finally:
        if tmp.exists():
            shutil.rmtree(tmp)
    print("BUILD_CONFIG_IMPORTED_OK")

try:
    main()
except Exception:
    print("BUILD_CONFIG_IMPORT_FAILED")
    sys.exit(1)
PY
# Preserve the existing dispatcher and all currently authorized operations.
python3 - /usr/local/bin/kroziq-admin-ssh "$work/dispatcher" <<'PY'
from pathlib import Path
import sys
p = Path(sys.argv[1]).read_text()
marker = 'case "$' + '{SSH_ORIGINAL_COMMAND:-}" in\n'
assert p.count(marker) == 1 and "import-build-config)" not in p
p = p.replace(marker, marker + '  import-build-config) exec /usr/bin/sudo -n /usr/local/sbin/kroziq-import-build-config ;;\n')
Path(sys.argv[2]).write_text(p)
PY
printf '%s\n' 'kroziq-admin ALL=(root) NOPASSWD: /usr/local/sbin/kroziq-import-build-config ""' > "$work/policy"
chmod 0440 "$work/policy"
visudo -cf "$work/policy" >/dev/null
/bin/sh -n "$work/dispatcher"
python3 -c 'import ast,sys; ast.parse(open(sys.argv[1]).read())' "$work/import"
install -d -o root -g kroziq-build -m 0750 /etc/kroziq-build
install -o root -g root -m 0755 "$work/import" /usr/local/sbin/kroziq-import-build-config
install -o root -g root -m 0440 "$work/policy" /etc/sudoers.d/kroziq-import-build-config
install -o root -g root -m 0755 "$work/dispatcher" /usr/local/bin/kroziq-admin-ssh.new
mv -f /usr/local/bin/kroziq-admin-ssh.new /usr/local/bin/kroziq-admin-ssh
echo KROZIQ_BUILD_IMPORT_READY
