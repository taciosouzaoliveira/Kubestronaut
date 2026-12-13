#!/bin/bash
set -euo pipefail
umask 077
mkdir -p state/bin ansible/inventory
test -f state/ks.key || ssh-keygen -q -t ed25519 -N '' -f state/ks.key
if ! command -v mkisofs >/dev/null; then
 printf '%s\n' '#!/bin/sh' 'exec xorriso -as mkisofs "$@"' > state/bin/mkisofs
 chmod +x state/bin/mkisofs
 export PATH="$PWD/state/bin:$PATH"
fi
if ! test -s state/ks-base.img; then
 url=https://cloud-images.ubuntu.com/minimal/releases/noble/release
 file=ubuntu-24.04-minimal-cloudimg-amd64.img
 curl -fsSL "$url/$file" -o state/ks-download.img
 curl -fsSL "$url/SHA256SUMS" | awk -v f="*$file" '$2==f {print $1"  state/ks-download.img"}' | sha256sum -c -
 mv state/ks-download.img state/ks-base.img
fi
terraform -chdir=terraform init -no-color
terraform -chdir=terraform apply -auto-approve -no-color
terraform -chdir=terraform output -raw inventory > ansible/inventory/hosts
echo >> ansible/inventory/hosts
# O provider 0.8.3 pode iniciar o domínio mesmo com running=false.
if [[ $(terraform -chdir=terraform output -raw workers) == 1 ]] &&
   virsh -c qemu:///system list --name | grep -qx ks-w2; then
 virsh -c qemu:///system shutdown ks-w2
fi
