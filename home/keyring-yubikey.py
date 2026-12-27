"""Unlock the GNOME login keyring with a touch of the YubiKey (./keyring.nix).

enroll  makes a credential on the key and sets the keyring's password to the
        secret the key derives from it (FIDO2 hmac-secret)
unlock  has the key derive that secret again and unlocks the keyring with it
"""

import base64
import getpass
import json
import os
import secrets
import socket
import struct
import subprocess
import sys
import time
from pathlib import Path

HOME = Path.home()
# credential id and salt: like an ssh sk handle, useless without the key
STATE = (
    Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config") / "keyring-yubikey.json"
)
KEYRING = (
    Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local/share")
    / "keyrings/login.keyring"
)
RP = "keyring.local"

# gnome-keyring's daemon/control/gkd-control-codes.h; what its PAM module uses
OP_UNLOCK, OP_CHANGE, OP_QUIT = 1, 2, 3
RESULTS = {0: "ok", 1: "wrong password", 2: "failed", 3: "no daemon"}


class Error(Exception):
    pass


def random_b64():
    return base64.b64encode(secrets.token_bytes(32)).decode()


def fido(tool, *args, lines):
    try:
        p = subprocess.run(
            [tool, *args],
            input="\n".join(lines) + "\n",
            capture_output=True,
            text=True,
            timeout=60,
        )
    except subprocess.TimeoutExpired:
        raise Error("the YubiKey wasn't touched in time") from None
    if p.returncode:
        raise Error(p.stderr.strip() or f"{tool} failed")
    return p.stdout.splitlines()


def device():
    p = subprocess.run(["fido2-token", "-L"], capture_output=True, text=True)
    for line in p.stdout.splitlines():
        if line.startswith("/dev/hidraw"):
            return line.split(": ")[0]
    raise Error("no YubiKey plugged in")


def derive(dev, state):
    out = fido(
        "fido2-assert",
        "-G",
        "-h",
        dev,
        lines=[random_b64(), RP, state["credential"], state["salt"]],
    )
    # hash, rp, authenticator data, signature, hmac secret
    if len(out) != 5 or len(base64.b64decode(out[4])) != 32:
        raise Error("the YubiKey returned no hmac secret")
    return out[4]


def control(op, *args):
    """One request to the running gnome-keyring-daemon, started if need be."""
    subprocess.run(
        ["busctl", "--user", "--quiet", "call", "org.freedesktop.DBus"]
        + ["/org/freedesktop/DBus", "org.freedesktop.DBus", "StartServiceByName"]
        + ["su", "org.freedesktop.secrets", "0"],
        check=True,
    )
    body = struct.pack(">I", op)
    for arg in args:
        body += struct.pack(">I", len(arg.encode())) + arg.encode()
    with socket.socket(socket.AF_UNIX) as s:
        s.settimeout(10)
        s.connect(os.environ["XDG_RUNTIME_DIR"] + "/keyring/control")
        # a lone byte first: the daemon reads the peer's credentials with it
        s.sendall(b"\0" + struct.pack(">I", len(body) + 4) + body)
        reply = b""
        while len(reply) < 8 and (part := s.recv(8 - len(reply))):
            reply += part
    if len(reply) != 8:
        raise Error("gnome-keyring closed the connection")
    result = struct.unpack(">II", reply)[1]
    if result:
        raise Error(f"gnome-keyring: {RESULTS.get(result, result)}")


def quit_daemon():
    """Stop the daemon; D-Bus starts it again when it's next needed."""
    control(OP_QUIT)
    for _ in range(50):
        p = subprocess.run(
            ["busctl", "--user", "--quiet", "call", "org.freedesktop.DBus"]
            + ["/org/freedesktop/DBus", "org.freedesktop.DBus", "GetNameOwner"]
            + ["s", "org.freedesktop.secrets"],
            capture_output=True,
        )
        if p.returncode:
            return
        time.sleep(0.1)
    raise Error("gnome-keyring didn't stop")


def unlocked():
    p = subprocess.run(
        ["busctl", "--user", "get-property", "org.freedesktop.secrets"]
        + ["/org/freedesktop/secrets/collection/login"]
        + ["org.freedesktop.Secret.Collection", "Locked"],
        capture_output=True,
        text=True,
    )
    return p.stdout.strip() == "b false"


def notify(text, *args):
    """Show a notification, return its id; the terminal gets the text too."""
    print(text, file=sys.stderr)
    p = subprocess.run(
        ["notify-send", "--print-id", "--app-name=keyring", *args, "Keyring", text],
        capture_output=True,
        text=True,
    )
    return p.stdout.strip()


def enroll():
    if STATE.exists():
        raise Error(f"already enrolled; move {STATE} away to start over")
    dev = device()
    old = None
    if KEYRING.exists():
        old = getpass.getpass("Current keyring password: ")

    print("Touch the YubiKey (1/2)")
    cred = fido(
        "fido2-cred",
        "-M",
        "-h",
        dev,
        "es256",
        lines=[random_b64(), RP, getpass.getuser(), random_b64()],
    )
    state = {"credential": cred[4], "salt": random_b64()}
    print("Touch the YubiKey (2/2)")
    password = derive(dev, state)

    # on disk before the password changes, in place only once it has
    STATE.parent.mkdir(parents=True, exist_ok=True)
    tmp = STATE.with_suffix(".tmp")
    with open(os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as f:
        json.dump(state, f)
    if old is None:
        control(OP_UNLOCK, password)  # creates the keyring
        # which apps only get to see after a restart of the daemon
        quit_daemon()
    else:
        control(OP_CHANGE, old, password)
    control(OP_UNLOCK, password)
    tmp.rename(STATE)
    print("Done. Without the YubiKey this password opens the keyring; keep it")
    print(f"in keepass:\n\n  {password}\n")


def unlock():
    if not STATE.exists() or unlocked():
        return
    state = json.loads(STATE.read_text())
    note = "0"
    try:
        dev = device()
        note = notify("Touch the YubiKey to unlock", "--expire-time=60000") or "0"
        control(OP_UNLOCK, derive(dev, state))
        notify("Unlocked", f"--replace-id={note}", "--expire-time=2000")
    except (Error, OSError, subprocess.CalledProcessError) as e:
        notify(
            f"Still locked: {e}. Retry with `keyring-yubikey unlock`",
            f"--replace-id={note}",
            "--expire-time=10000",
        )
        sys.exit(1)


if __name__ == "__main__":
    commands = {"enroll": enroll, "unlock": unlock}
    if len(sys.argv) != 2 or sys.argv[1] not in commands:
        sys.exit("usage: keyring-yubikey enroll|unlock")
    try:
        commands[sys.argv[1]]()
    except (Error, OSError, subprocess.CalledProcessError) as e:
        sys.exit(f"keyring-yubikey: {e}")
