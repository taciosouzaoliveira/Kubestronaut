#!/bin/bash
set -euo pipefail
profile=${1:-cka}
if [[ $profile == cks ]]; then export KS_CNI=cilium; fi
limit=ks-cp,ks-w1
if [[ $(terraform -chdir=terraform output -raw workers) == 2 ]]; then limit=all; fi
ansible-playbook ansible/site.yml --limit "$limit" -e "profile=$profile cni=${KS_CNI:-calico}"
for name in local-path metrics-server gateway-api ingress; do
 bash scripts/ssh.sh cp bash -s -- on "$name" <addons/manage.sh
done
if [[ $profile == ckad ]]; then
 bash scripts/ssh.sh cp bash -se <<'CKAD'
set -eu
work=$(mktemp -d)
cd "$work"
echo ks-ckad >hello
printf "FROM scratch\nCOPY hello /hello\n" >Containerfile
podman build --pull=never -t localhost/ks-ckad-test .
podman image exists localhost/ks-ckad-test
podman rmi localhost/ks-ckad-test
rm hello Containerfile
rmdir "$work"
CKAD
fi
bash scripts/verify.sh
