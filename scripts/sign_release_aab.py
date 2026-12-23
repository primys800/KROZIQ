"""Offline, owner-controlled upload-key signing. Never uploads to Google Play.

Requires JDK tools and a trusted local bundletool jar. Passwords are read from
KROZIQ_UPLOAD_STOREPASS and KROZIQ_UPLOAD_KEYPASS or prompted without echo.
The expected certificate fingerprint must be obtained independently.
"""
import argparse
import base64
import getpass
import hashlib
import os
from pathlib import Path
import re
import subprocess
import tempfile
import zipfile

def run(*args, env=None, capture=False):
    return subprocess.run(args, check=True, env=env, text=True,
                          stdout=subprocess.PIPE if capture else None).stdout

def cert_fingerprint(text):
    cert = re.search(r"-----BEGIN CERTIFICATE-----\s*(.*?)\s*-----END CERTIFICATE-----", text, re.S)
    if not cert:
        raise ValueError("Certificate not found")
    return hashlib.sha256(base64.b64decode(cert.group(1))).hexdigest().upper()

def sha256(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()

def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--input", required=True, type=Path)
    p.add_argument("--output", required=True, type=Path)
    p.add_argument("--bundletool", required=True, type=Path)
    p.add_argument("--keystore", required=True, type=Path)
    p.add_argument("--alias", required=True)
    p.add_argument("--expected-sha256", required=True)
    a = p.parse_args()
    expected = a.expected_sha256.replace(":", "").upper()
    if not re.fullmatch("[0-9A-F]{64}", expected):
        p.error("Expected independently verified SHA-256 certificate fingerprint")
    for path in (a.input, a.bundletool, a.keystore):
        if not path.is_file():
            p.error("Missing input: " + str(path))
    if a.input.suffix != ".aab" or a.output.suffix != ".aab" or a.output.exists():
        p.error("Require an existing unsigned .aab and a new .aab output path")
    if a.input.resolve() == a.output.resolve():
        p.error("Do not replace the unsigned bundle")
    with zipfile.ZipFile(a.input) as z:
        if any(re.fullmatch(r"META-INF/[^/]+\.(SF|RSA|DSA|EC)", n, re.I)
               for n in z.namelist()):
            p.error("Input already signed")
    env = os.environ.copy()
    for name, prompt in [("KROZIQ_UPLOAD_STOREPASS", "Upload keystore password: "),
                         ("KROZIQ_UPLOAD_KEYPASS", "Upload key password: ")]:
        if not env.get(name):
            env[name] = getpass.getpass(prompt)
        if not env[name]:
            p.error("Empty password")
    opts = ["-keystore", str(a.keystore.resolve()),
            "-storepass:env", "KROZIQ_UPLOAD_STOREPASS"]
    public_cert = run("keytool", "-exportcert", "-rfc", *opts,
                      "-alias", a.alias, env=env, capture=True)
    if cert_fingerprint(public_cert) != expected:
        raise SystemExit("Upload certificate fingerprint mismatch; refusing to sign")
    run("java", "-jar", str(a.bundletool), "validate", "--bundle=" + str(a.input))
    a.output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="kroziq-sign-", dir=a.output.parent) as tmp:
        signed = Path(tmp) / "signed.aab"
        run("jarsigner", *opts, "-keypass:env", "KROZIQ_UPLOAD_KEYPASS",
            "-sigalg", "SHA256withRSA", "-digestalg", "SHA-256",
            "-signedjar", str(signed), str(a.input), a.alias, env=env)
        run("jarsigner", "-verify", "-strict", *opts, str(signed), env=env)
        actual = cert_fingerprint(run("keytool", "-printcert", "-rfc", "-jarfile",
                                      str(signed), capture=True))
        if actual != expected:
            raise SystemExit("Signed certificate fingerprint mismatch")
        run("java", "-jar", str(a.bundletool), "validate", "--bundle=" + str(signed))
        # Hard-link creation fails if the output already exists, including a race.
        os.link(signed, a.output)
    print("Verified upload certificate SHA-256:", expected)
    print("Unsigned AAB SHA-256:", sha256(a.input))
    print("Signed AAB SHA-256:", sha256(a.output))
    print("Saved locally:", a.output, "— NOT uploaded to Google Play")

if __name__ == "__main__":
    main()
