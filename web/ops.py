"""Comandos locais do painel. Nenhum argumento livre é passado ao shell."""
import json
import os
import re
import subprocess as sp
import sys
import time
from pathlib import Path
from xml.etree import ElementTree as ET

os.environ["LC_ALL"] = "C.UTF-8"
VM = ("ks-cp", "ks-w1", "ks-w2")
PROFILES = ("cka", "ckad", "cks")
BASE = "local-path metrics-server gateway-api ingress".split()
SEC = "falco trivy sbom kube-bench gvisor apparmor seccomp audit encryption image-policy psa wireguard".split()
V = ["virsh", "-c", "qemu:///system"]
SSH = ["bash", "scripts/ssh.sh", "cp"]
K = SSH + ["kubectl", "--request-timeout=12s"]
PROFILE = Path("state/profile")


def run(*args):
    return sp.check_output(args, text=True, stderr=sp.DEVNULL).strip()


def require(ok):
    if not ok:
        raise ValueError("parâmetro inválido")


def dns(value):
    require(re.fullmatch(r"[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?", value))
    return value


def profile():
    p = PROFILE.read_text().strip()
    require(p in PROFILES)
    return p


def command(d):
    op = d["op"]
    name = d.get("name", "")
    ns = d.get("ns", "")
    if op in ("start", "stop", "reset", "verify", "worker2-on", "worker2-off"):
        return ["make", op, "PROFILE=" + profile()]
    if op in ("addon-on", "addon-off"):
        require(name in BASE or (profile() == "cks" and name in SEC))
        return ["make", op, "NAME=" + name]
    if op in ("ligar", "desligar"):
        require(name in VM[:2])
        return V + ["start" if op == "ligar" else "shutdown", name]
    if op == "perfil":
        require(name in PROFILES)
        return ["perfil", name]
    if op == "namespace":
        return K + ["create", "namespace", dns(name)]
    dns(ns)
    dns(name)
    require(not ns.startswith(("kube-", "ks-", "local-path-")))
    prefix = K + ["-n", ns]
    if op == "deployment":
        image = d["image"]
        require(re.fullmatch(r"[a-z0-9][a-zA-Z0-9./:_-]{0,200}", image))
        return prefix + ["create", "deployment", name, "--image=" + image]
    if op == "scale":
        require(d["count"] in list("012345"))
        return prefix + ["scale", "deployment", name, "--replicas=" + d["count"]]
    if op == "service":
        port = d["port"]
        require(port.isdecimal() and 1 <= int(port) <= 65535)
        return prefix + ["expose", "deployment", name, "--port=" + str(int(port))]
    if op == "delete":
        kind = d["kind"]
        require(kind in ("deployment", "service", "namespace"))
        require(kind != "namespace" or (name == ns and ns != "default"))
        require(not (name == "kubernetes" and ns == "default"))
        return prefix + ["delete", kind, name, "--wait=false"]
    raise ValueError("ação desconhecida")


def switch(target):
    old = profile()
    snap = "ks-" + target + "-clean"
    for vm in VM:
        tree = ET.fromstring(run(*V, "snapshot-dumpxml", vm, snap))
        disk = tree.find("./domain/devices/disk[@device='disk']/source")
        suffix = "-cks" if target == "cks" else ""
        require(tree.findtext("state") == "shutoff" and tree.findtext("domain/name") == vm)
        require(disk.get("file") == f"/var/lib/libvirt/ks-pool/{vm}{suffix}.qcow2")
    known = Path("state/ks-known")
    family = lambda p: "cks" if p == "cks" else "calico"
    other = Path("state/ks-known-" + family(target))
    if family(old) != family(target):
        require(known.is_file() and other.is_file())
    run("make", "stop")
    for vm in VM:
        run(*V, "snapshot-revert", vm, snap)
    if family(old) != family(target):
        known.replace("state/ks-known-" + family(old))
        other.replace(known)
    PROFILE.write_text(target + "\n")
    for name in SEC:
        Path("state/addons", name).unlink(missing_ok=True)
    run("make", "start")


def api(d):
    ns = d.get("ns", "")
    if ns:
        dns(ns)
    args = ["-n", ns] if ns else ["-A"]
    rows = run(*K, "get", "pods,deployments,services,namespaces", *args,
               "--no-headers", "-o", "custom-columns=K:.kind,N:.metadata.namespace,"
               "M:.metadata.name,S:.status.phase,R:.status.readyReplicas,"
               "D:.spec.replicas,I:.spec.clusterIP,P:.spec.ports[*].port")
    return [line.split() for line in rows.splitlines()]


def logs(d):
    require(len(d["name"]) < 254)
    for label in d["name"].split("."):
        dns(label)
    return run(*K, "-n", dns(d["ns"]), "logs", d["name"],
               "--all-containers", "--tail=150", "--limit-bytes=64000")[-64000:]


def cpu():
    parts = list(map(int, Path("/proc/stat").read_text().splitlines()[0].split()[1:9]))
    return sum(parts), sum(parts[3:5])


def status():
    a, b = cpu()
    stats = {}
    for vm in VM:
        try:
            stats[vm] = run(*V, "snapshot-list", vm, "--name").splitlines()
        except sp.CalledProcessError:
            stats[vm] = []
    data = json.loads(run("make", "-s", "status", "FORMAT=json"))
    data["profiles"] = [p for p in PROFILES if all("ks-" + p + "-clean" in s for s in stats.values())]
    data["snapshots"] = stats
    data["swap"] = list(map(int, run("free", "-m").splitlines()[2].split()[1:3]))
    data["ksm"] = int(Path("/sys/kernel/mm/ksm/pages_sharing").read_text()) * os.sysconf("SC_PAGE_SIZE") // 1048576
    zram = Path("/sys/block/zram0/mm_stat")
    data["zram"] = [int(x)//1048576 for x in zram.read_text().split()[:3]] if zram.exists() else [0]*3
    time.sleep(0.15)
    c, e = cpu()
    data["cpu"] = round(100 * (1 - (e-b)/max(c-a, 1)))
    return data


def main():
    mode = sys.argv[1]
    d = json.load(sys.stdin)
    if mode in ("action", "check"):
        cmd = command(d)
        if mode == "check":
            print(" ".join(cmd[len(K):] if cmd[:len(K)] == K else cmd))
        elif cmd[0] == "perfil":
            switch(cmd[1])
        else:
            run(*cmd)
    else:
        print(json.dumps({"resources": api, "status": lambda _: status(), "logs": logs}[mode](d)))


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print("Confira o estado do laboratório e a conexão SSH." if isinstance(exc, sp.CalledProcessError)
              else "Verifique os parâmetros e os snapshots disponíveis.")
        sys.exit(1)
