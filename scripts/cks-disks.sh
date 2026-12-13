#!/bin/bash
set -euo pipefail
export LC_ALL=C.UTF-8
v(){ virsh -c qemu:///system "$@"; }
terraform -chdir=terraform apply -target=libvirt_volume.cks -auto-approve -no-color
for vm in ks-cp ks-w1 ks-w2; do
 [[ $(v domstate "$vm") == 'shut off' ]]
 v dumpxml "$vm" >"state/$vm-before-cks.xml"
 sed "s|/ks-pool/$vm.qcow2|/ks-pool/$vm-cks.qcow2|" "state/$vm-before-cks.xml" >"state/$vm-cks.xml"
 grep -q "/ks-pool/$vm-cks.qcow2" "state/$vm-cks.xml"
 v define "state/$vm-cks.xml"
done
if test -f state/ks-known; then mv state/ks-known state/ks-known-calico; fi
echo cks >state/profile
