#!/bin/bash
set -euo pipefail
cp_cmd(){ bash scripts/ssh.sh cp "$@"; }
toggle(){ bash addons/security.sh "$1" "$2"; }
toggle on trivy
cp_cmd 'trivy image --scanners secret --image-src remote alpine:3.22'
cp_cmd 'trivy image --scanners license --image-src remote alpine:3.22'
toggle off trivy
toggle on sbom
cp_cmd 'grep -q alpine ~/ks-sbom.json'
toggle off sbom
toggle on apparmor
toggle on seccomp
toggle on gvisor
ns=ks-check-$RANDOM
cp_cmd kubectl create ns "$ns"
trap 'cp_cmd kubectl delete ns "$ns" --wait=false' EXIT
cp_cmd kubectl -n "$ns" apply -f - <<'YAML'
apiVersion: v1
kind: Pod
metadata: {name: sandbox}
spec:
  runtimeClassName: gvisor
  containers:
  - {name: test, image: 'busybox:1.37', command: [sleep, '1200']}
---
apiVersion: v1
kind: Pod
metadata: {name: confined}
spec:
  containers:
  - name: test
    image: busybox:1.37
    command: [sleep, '1200']
    securityContext:
      appArmorProfile: {type: Localhost, localhostProfile: ks-lab}
      seccompProfile: {type: Localhost, localhostProfile: ks-lab.json}
YAML
cp_cmd kubectl -n "$ns" wait pod/sandbox pod/confined --for=condition=Ready --timeout=150s
cp_cmd kubectl -n "$ns" exec sandbox -- uname -a
cp_cmd kubectl -n "$ns" exec confined -- cat /proc/self/attr/current | grep ks-lab
cp_cmd kubectl -n "$ns" delete pod sandbox
toggle off gvisor
toggle on falco
sleep 8
cp_cmd "script -qec 'kubectl -n $ns exec -it confined -- sh -c \"echo ks-falco\"' /dev/null"
sleep 5
cp_cmd 'kubectl -n ks-falco logs ds/falco -c falco --since=30s' | grep -Ei 'shell.*(container|terminal)|terminal shell'
toggle off falco
cp_cmd kubectl delete ns "$ns"
trap - EXIT
toggle off seccomp
toggle off apparmor
