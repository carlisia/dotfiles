#!/usr/bin/env -S uv run --quiet --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["cryptography"]
# ///
"""Print the leetcode.com cookie string leetcode.nvim wants, read from a local browser.

Reads the csrftoken and LEETCODE_SESSION cookies from a Chromium-based browser's
cookie database on macOS, decrypts them with the browser's key from the login
Keychain, and prints "csrftoken=...; LEETCODE_SESSION=..." to stdout. Nothing is
written to disk except a temporary copy of the cookie database, removed on exit.

The first run triggers a Keychain prompt for "<Browser> Safe Storage"; "Always Allow"
stops it from asking again.

Usage: leetcode-cookie.py [--browser edge|chrome|brave|arc] [--profile Default]
"""

import argparse
import hashlib
import shutil
import sqlite3
import subprocess
import sys
import tempfile
from pathlib import Path

from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes

SUPPORT = Path.home() / "Library" / "Application Support"

# browser -> (user data dir, Keychain service holding the cookie key)
BROWSERS = {
    "edge": (SUPPORT / "Microsoft Edge", "Microsoft Edge Safe Storage"),
    "chrome": (SUPPORT / "Google" / "Chrome", "Chrome Safe Storage"),
    "brave": (SUPPORT / "BraveSoftware" / "Brave-Browser", "Brave Safe Storage"),
    "arc": (SUPPORT / "Arc" / "User Data", "Arc Safe Storage"),
}

WANTED = ("csrftoken", "LEETCODE_SESSION")


def fail(msg: str) -> None:
    print(f"leetcode-cookie: {msg}", file=sys.stderr)
    sys.exit(1)


def keychain_key(service: str) -> bytes:
    """Derive the AES key Chromium on macOS uses for cookie values."""
    res = subprocess.run(
        ["security", "find-generic-password", "-w", "-s", service],
        capture_output=True,
        text=True,
    )
    if res.returncode != 0:
        fail(f"no Keychain entry '{service}' (or access denied): {res.stderr.strip()}")
    password = res.stdout.strip().encode()
    return hashlib.pbkdf2_hmac("sha1", password, b"saltysalt", 1003, 16)


def decrypt(blob: bytes, key: bytes, strip_host_hash: bool) -> str:
    """Decrypt a "v10"-prefixed Chromium cookie value (AES-128-CBC, IV of spaces)."""
    if not blob.startswith(b"v10"):
        fail("unsupported cookie encryption (no v10 prefix)")
    dec = Cipher(algorithms.AES(key), modes.CBC(b" " * 16)).decryptor()
    plain = dec.update(blob[3:]) + dec.finalize()
    plain = plain[: -plain[-1]]  # PKCS#7 padding
    if strip_host_hash:  # DB version >= 24 prefixes SHA-256(host_key)
        plain = plain[32:]
    return plain.decode()


def find_db(root: Path, profile: str) -> Path:
    for rel in ("Cookies", "Network/Cookies"):
        p = root / profile / rel
        if p.is_file():
            return p
    fail(f"no cookie database under {root / profile}")


def read_cookies(db: Path, key: bytes) -> dict[str, str]:
    with tempfile.TemporaryDirectory() as tmp:
        copy = Path(tmp) / "Cookies"
        shutil.copyfile(db, copy)  # the browser holds a lock on the live file
        con = sqlite3.connect(copy)
        try:
            row = con.execute("select value from meta where key = 'version'").fetchone()
            strip = int(row[0]) >= 24 if row else False
            rows = con.execute(
                "select name, value, encrypted_value from cookies"
                " where host_key in ('leetcode.com', '.leetcode.com')"
                f" and name in ({','.join('?' * len(WANTED))})",
                WANTED,
            ).fetchall()
        finally:
            con.close()
    return {n: v or decrypt(ev, key, strip) for n, v, ev in rows}


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--browser", choices=BROWSERS, default="edge")
    ap.add_argument("--profile", default="Default")
    args = ap.parse_args()

    root, service = BROWSERS[args.browser]
    cookies = read_cookies(find_db(root, args.profile), keychain_key(service))

    missing = [n for n in WANTED if not cookies.get(n)]
    if missing:
        fail(
            f"{', '.join(missing)} not found in {args.browser}/{args.profile};"
            " sign in at leetcode.com in that browser first"
        )
    print("; ".join(f"{n}={cookies[n]}" for n in WANTED))


if __name__ == "__main__":
    main()
