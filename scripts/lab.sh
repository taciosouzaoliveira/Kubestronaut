#!/bin/bash
set -euo pipefail
export LC_ALL=C.UTF-8
v(){ virsh -c qemu:///system "$@"; }
running(){ [[ $(v domstate "$1") == running ]]; }
start(){ local nodes="ks-cp ks-w1"; if [[ $(terraform -chdir=terraform output -raw workers 2>/dev/null) == 2 ]]; then nodes+=" ks-w2"; fi; for n in $nodes; do running "$n" || v start "$n"; done; }
stop(){
 for n in ks-w2 ks-w1 ks-cp; do
  if running "$n"; then v shutdown "$n"; fi
 done
 for n in ks-w2 ks-w1 ks-cp; do
  for i in {1..210}; do running "$n" || break; sleep 1; done
  [[ $(v domstate "$n") == 'shut off' ]] || exit 1
 done
}
profile=$(cat state/profile 2>/dev/null || echo "$PROFILE")
case $profile in cka|ckad|cks) ;; *) exit 2;; esac
snap=ks-$profile-clean
case $1 in
 up)
 if [[ $profile != cks && $PROFILE == cks ]]; then
  stop
  bash scripts/cks-disks.sh
  profile=cks
  snap=ks-cks-clean
 fi
 if [[ $profile == cka && $PROFILE == ckad ]]; then profile=ckad; snap=ks-ckad-clean; fi
 [[ $profile == "$PROFILE" ]] || { echo 'Troca de perfil requer um cluster limpo'; exit 1; }
 bash scripts/provision.sh
 start
 bash scripts/configure.sh "$profile"
 echo "$profile" >state/profile
 if ! v snapshot-info ks-cp "$snap" >/dev/null 2>&1; then
  stop
  for n in ks-w2 ks-w1 ks-cp; do v snapshot-create-as "$n" "$snap"; done
  start
 fi;;
 stop|start) "$1";;
 reset)
 for n in ks-cp ks-w1 ks-w2; do v snapshot-info "$n" "$snap" >/dev/null; done
 stop
 for n in ks-cp ks-w1 ks-w2; do v snapshot-revert "$n" "$snap"; done
 if [[ $profile == cks ]]; then for a in falco trivy sbom kube-bench gvisor apparmor seccomp audit encryption image-policy psa wireguard; do rm -f "state/addons/$a"; done; fi
 start;;
 status|addons) python3 scripts/status.py "$1";;
 addon-on|addon-off)
 [[ $NAME =~ ^[a-z0-9-]+$ ]]
 case $NAME in
 local-path|metrics-server|gateway-api|ingress) bash scripts/ssh.sh cp bash -s -- "${1#addon-}" "$NAME" <addons/manage.sh;;
 *) [[ $profile == cks ]]; bash addons/security.sh "${1#addon-}" "$NAME";;
 esac;;
 worker2-on)
 running ks-w2 || v start ks-w2
 ansible-playbook ansible/site.yml --limit ks-w2
 bash scripts/ssh.sh cp 'kubectl wait node/ks-w2 --for=condition=Ready --timeout=300s';;
 worker2-off)
 bash scripts/ssh.sh cp 'kubectl drain ks-w2 --ignore-daemonsets --delete-emptydir-data && kubectl delete node ks-w2'
 bash scripts/ssh.sh w2 'sudo kubeadm reset -f'
 v shutdown ks-w2;;
 destroy)
 python3 scripts/validate-state.py
 read -rp 'Digite ks-destroy para excluir o lab: ' answer
 [[ $answer == ks-destroy ]]
 stop
 for n in ks-cp ks-w1 ks-w2; do
  while read -r s; do
   [[ $s =~ ^ks-(cka|ckad|cks)-clean$ ]] || continue
   v snapshot-delete "$n" "$s"
  done < <(v snapshot-list "$n" --name)
 done
 terraform -chdir=terraform destroy
 if [[ -z $(terraform -chdir=terraform state list) ]]; then rm -f state/profile state/ks-known; fi;;
esac
