#!/bin/bash
set -euo pipefail
case $2 in
 gvisor)
 if [[ $1 == on ]]; then
  if ! command -v runsc; then
   curl -fsSL https://gvisor.dev/archive.key -o /tmp/ks-gvisor.asc
   gpg --batch --yes --dearmor -o /etc/apt/keyrings/ks-gvisor.gpg /tmp/ks-gvisor.asc
   echo 'deb [arch=amd64 signed-by=/etc/apt/keyrings/ks-gvisor.gpg] https://storage.googleapis.com/gvisor/releases release main' >/etc/apt/sources.list.d/ks-gvisor.list
   apt-get update
   apt-get install -y runsc
  fi
  if ! grep -q 'runtimes.runsc]' /etc/containerd/config.toml; then
   if grep -q 'io.containerd.cri.v1.runtime' /etc/containerd/config.toml; then plugin=io.containerd.cri.v1.runtime; else plugin=io.containerd.grpc.v1.cri; fi
   printf '\n[plugins."%s".containerd.runtimes.runsc]\n  runtime_type = "io.containerd.runsc.v1"\n' "$plugin" >>/etc/containerd/config.toml
   systemctl restart containerd
  fi
 fi;;
 apparmor)
 file=/etc/apparmor.d/ks-lab
 if [[ $1 == on ]]; then
  command -v apparmor_parser || apt-get install -y apparmor
  cat >"$file" <<'PROFILE'
profile ks-lab flags=(attach_disconnected,mediate_deleted) {
  file,
  network,
  capability,
  signal,
  deny /etc/shadow r,
}
PROFILE
  apparmor_parser -r "$file"
 elif [[ -e $file ]]; then apparmor_parser -R "$file"; rm "$file"; fi;;
 seccomp)
 mkdir -p /var/lib/kubelet/seccomp
 file=/var/lib/kubelet/seccomp/ks-lab.json
 if [[ $1 == on ]]; then
  echo '{"defaultAction":"SCMP_ACT_ALLOW","syscalls":[{"names":["unshare"],"action":"SCMP_ACT_ERRNO"}]}' >"$file"
 else rm -f "$file"; fi;;
esac
