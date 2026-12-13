#!/bin/bash
set -euo pipefail
case $2 in
 falco)
 if [[ $1 == on ]]; then
  helm repo add falcosecurity https://falcosecurity.github.io/charts --force-update
  kubectl label node ks-w1 ks-falco=true --overwrite
  if kubectl get node ks-w2 >/dev/null 2>&1; then kubectl label node ks-w2 ks-falco=true --overwrite; fi
  helm upgrade --install falco falcosecurity/falco --version 9.2.2 -n ks-falco --create-namespace \
   --set driver.kind=modern_ebpf,collectors.kubernetes.enabled=false,falcoctl.artifact.follow.enabled=false \
   --set-string nodeSelector.ks-falco=true --set resources.requests.memory=128Mi,resources.limits.memory=384Mi \
   --wait --timeout 5m
  kubectl -n ks-falco rollout status ds/falco --timeout=300s
  kubectl -n ks-falco wait --for=condition=Ready pod --all --timeout=300s
 else helm uninstall falco -n ks-falco --ignore-not-found --wait; fi;;
 trivy|sbom)
 if [[ $1 == on ]]; then
  if ! command -v trivy; then
   mkdir -p ~/.ks
   cd ~/.ks
   url=https://github.com/aquasecurity/trivy/releases/download/v0.77.0
   file=trivy_0.77.0_Linux-64bit.tar.gz
   curl -fsSLO "$url/$file"
   curl -fsSL "$url/trivy_0.77.0_checksums.txt" | grep " $file$" | sha256sum -c -
   tar xzf "$file" trivy
   sudo install trivy /usr/local/bin/
  fi
  if [[ $2 == sbom ]]; then trivy image --format cyclonedx -o ~/ks-sbom.json alpine:3.22; fi
 fi;;
 kube-bench)
 if [[ $1 == on ]]; then
  kubectl create ns ks-bench --dry-run=client -o yaml | kubectl apply -f -
  kubectl -n ks-bench apply -f https://raw.githubusercontent.com/aquasecurity/kube-bench/v0.17.0/job.yaml
 else kubectl delete namespace ks-bench --ignore-not-found; fi;;
 psa)
 kubectl create ns ks-psa --dry-run=client -o yaml | kubectl apply -f -
 if [[ $1 == on ]]; then kubectl label ns ks-psa pod-security.kubernetes.io/enforce=restricted --overwrite
 else kubectl label ns ks-psa pod-security.kubernetes.io/enforce-; fi;;
 wireguard)
 enabled=false
 if [[ $1 == on ]]; then enabled=true; fi
 sudo env KUBECONFIG=/etc/kubernetes/admin.conf helm upgrade cilium cilium/cilium -n kube-system --version 1.20.5 --reuse-values --set encryption.enabled=$enabled,encryption.type=wireguard
 kubectl -n kube-system rollout restart ds/cilium
 kubectl -n kube-system rollout status ds/cilium --timeout=300s;;
 *) exit 2;;
esac
