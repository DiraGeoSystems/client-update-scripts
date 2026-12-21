#!/usr/bin/env python3
"""Weekly inventory report for the Pop!_OS client. Report only, installs nothing.

Runs as root from dira-inventory.timer. Encrypts the report with the inventory certificate (openssl cms, same format
as Protect-CmsMessage on Windows) and sends it through SMTP2GO with this machine's own key.
"""
import base64
import datetime
import json
import os
import shutil
import socket
import subprocess
import urllib.request

VERSION = "0.1.0"
RECIPIENT = "it-inventory@dirageosystems.ch"
SENDER = "Dira Inventory <inventory@dirageo.com>"
ETC = "/etc/dira-inventory"


def run(*cmd):
    r = subprocess.run(cmd, capture_output=True, text=True)
    return r.stdout if r.returncode == 0 else ""


def os_release():
    with open("/etc/os-release") as f:
        pairs = (line.rstrip("\n").split("=", 1) for line in f if "=" in line)
        return {k: v.strip('"') for k, v in pairs}


def apt_status():
    subprocess.run(["apt-get", "update", "-qq"], capture_output=True)   # fresh lists, or the counts are stale
    inst = [l for l in run("apt-get", "-s", "upgrade").splitlines() if l.startswith("Inst ")]
    return len(inst), sum("-security" in l for l in inst)


def manual_packages():
    versions = dict(l.split("\t", 1) for l in run("dpkg-query", "-W", "-f", "${Package}\t${Version}\n").splitlines() if "\t" in l)
    return [{"name": p, "version": versions.get(p)} for p in run("apt-mark", "showmanual").split()]


def flatpaks():
    if not shutil.which("flatpak"):
        return None
    rows = (l.split("\t") for l in run("flatpak", "list", "--app", "--columns=application,version").splitlines())
    return [{"name": r[0], "version": r[1] if len(r) > 1 else None} for r in rows if r and r[0]]


def snaps():
    if not shutil.which("snap"):
        return None
    rows = (l.split() for l in run("snap", "list").splitlines()[1:])
    return [{"name": r[0], "version": r[1]} for r in rows if len(r) > 1]


def firmware_updates():
    if not shutil.which("fwupdmgr"):
        return None
    out = run("fwupdmgr", "get-updates", "--json")   # exits non-zero when there is nothing to update
    return len(json.loads(out).get("Devices", [])) if out else 0


def report():
    rel = os_release()
    pending, security = apt_status()
    return {
        "schema": 1,
        "host": socket.gethostname(),
        "userName": "root",
        "scriptVersion": VERSION,
        "sent": datetime.datetime.now().astimezone().isoformat(),
        "machine": {
            "time": datetime.datetime.now().astimezone().isoformat(),
            "scriptVersion": VERSION,
            "os": {
                "caption": rel.get("PRETTY_NAME"),
                "featureVersion": rel.get("VERSION_ID"),
                "build": os.uname().release,
                "rebootPending": os.path.exists("/var/run/reboot-required"),
                "pendingUpdates": pending,
                "securityUpdates": security,
                "firmwareUpdates": firmware_updates(),
            },
            "packages": manual_packages(),
            "flatpak": flatpaks(),
            "snap": snaps(),
            "failures": [],
        },
        "userPart": None,
    }


def send(body):
    cms = subprocess.run(["openssl", "cms", "-encrypt", "-aes256", "-outform", "PEM", f"{ETC}/inventory.pem"],
                         input=json.dumps(body).encode(), capture_output=True, check=True).stdout
    mail = {
        "sender": SENDER,
        "to": [RECIPIENT],
        "subject": "Dira inventory report",
        "text_body": "Encrypted inventory report attached.",
        "attachments": [{"filename": "report.cms", "mimetype": "application/octet-stream",
                         "fileblob": base64.b64encode(cms).decode()}],
    }
    with open(f"{ETC}/smtp2go.key") as f:
        key = f.read().strip()
    req = urllib.request.Request("https://api.smtp2go.com/v3/email/send", data=json.dumps(mail).encode(),
                                 headers={"Content-Type": "application/json", "X-Smtp2go-Api-Key": key})
    with urllib.request.urlopen(req, timeout=60) as r:
        data = json.load(r)["data"]
    if data.get("failed"):
        raise SystemExit(f"SMTP2GO send failed: {data.get('failures')}")


if __name__ == "__main__":
    send(report())
