#!/bin/bash
set -euo pipefail
mkdir -p ~/.ks
case $2 in
 local-path) url=https://raw.githubusercontent.com/rancher/local-path-provisioner/v0.0.38/deploy/local-path-storage.yaml;;
 metrics-server) url=https://github.com/kubernetes-sigs/metrics-server/releases/download/v0.9.1/components.yaml;;
 gateway-api) url=https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.7.0/standard-install.yaml;;
 ingress)
 if [[ $1 == on ]]; then
 helm repo add traefik https://traefik.github.io/charts --force-update
 helm upgrade --install ks-ingress traefik/traefik -n ks-ingress --create-namespace --set deployment.replicas=1,resources.limits.memory=96Mi,resources.limits.cpu=150m,service.spec.type=NodePort --version 43.2.0
 else helm uninstall ks-ingress -n ks-ingress --ignore-not-found; fi
 exit;;
 *) exit 2;;
esac
file=$HOME/.ks/$2.yaml
if [[ $1 == on ]]; then
 curl -fsSL "$url" -o "$file"
 if [[ $2 == metrics-server ]]; then
 sed -i '/- --secure-port=/a\        - --kubelet-insecure-tls' "$file"
 fi
 kubectl apply --server-side -f "$file"
else
 kubectl delete --ignore-not-found -f "$file"
fi
