#!/bin/bash
set -euo pipefail
action=$1
name=$2
case "$name" in
 gvisor|apparmor|seccomp)
 for node in w1 w2; do
  if virsh -c qemu:///system list --name | grep -qx ks-$node; then
   bash scripts/ssh.sh "$node" sudo bash -s -- "$action" "$name" <addons/worker.sh
  fi
 done
 if [[ $name == gvisor ]]; then
  if [[ $action == on ]]; then
   printf 'apiVersion: node.k8s.io/v1\nkind: RuntimeClass\nmetadata: {name: gvisor}\nhandler: runsc\n' | bash scripts/ssh.sh cp kubectl apply -f -
  else bash scripts/ssh.sh cp kubectl delete runtimeclass gvisor --ignore-not-found; fi
 fi;;
 audit|encryption|image-policy) bash scripts/ssh.sh cp sudo bash -s -- "$action" "$name" <addons/api.sh;;
 *) bash scripts/ssh.sh cp bash -s -- "$action" "$name" <addons/cks.sh;;
esac
bash scripts/ssh.sh cp kubectl get --raw=/readyz
mkdir -p state/addons
if [[ $action == on ]]; then touch "state/addons/$name"; else rm -f "state/addons/$name"; fi
