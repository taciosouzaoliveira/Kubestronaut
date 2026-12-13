"""Recusar destruição se o estado apontar para recursos fora do laboratório."""
import json
import subprocess
import sys

state = json.loads(subprocess.check_output(
    ["terraform", "-chdir=terraform", "show", "-json"]))
resources = state.get("values", {}).get("root_module", {}).get("resources", [])
allowed = {
    "libvirt_domain": {"ks-cp", "ks-w1", "ks-w2"},
    "libvirt_pool": {"ks-pool"},
    "libvirt_network": {"ks-net"},
    "libvirt_volume": {"ks-base.qcow2"} | {
        f"ks-{vm}{suffix}.qcow2" for vm in ("cp", "w1", "w2") for suffix in ("", "-cks")
    },
    "libvirt_cloudinit_disk": {"ks-cp.iso", "ks-w1.iso", "ks-w2.iso"},
}
for resource in resources:
    values = resource["values"]
    if values.get("name") not in allowed.get(resource["type"], set()):
        sys.exit("Recurso fora do laboratório. Destruição cancelada.")
    if resource["type"] in ("libvirt_volume", "libvirt_cloudinit_disk") and values["pool"] != "ks-pool":
        sys.exit("Pool inesperado. Destruição cancelada.")
if not resources or state["values"]["root_module"].get("child_modules"):
    sys.exit("Estado inesperado. Destruição cancelada.")
