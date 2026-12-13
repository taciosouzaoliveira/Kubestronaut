#!/bin/bash
set -euo pipefail
profile=${1:-cka}
limit=ks-cp,ks-w1
if [[ $(terraform -chdir=terraform output -raw workers) == 2 ]]; then limit=all; fi
ansible-playbook ansible/site.yml --limit "$limit" -e "profile=$profile"
for name in local-path metrics-server gateway-api ingress; do
 bash scripts/ssh.sh cp bash -s -- on "$name" <addons/manage.sh
done
bash scripts/verify.sh
