#!/bin/bash
set -euo pipefail
bash scripts/ssh.sh cp bash -se <<'REMOTE'
set -euo pipefail
kubectl get node ks-cp ks-w1
kubectl wait node --all --for=condition=Ready --timeout=300s
kubectl rollout status -n kube-system deployment/coredns --timeout=180s
ns=ks-test-$RANDOM
kubectl create ns "$ns"
trap 'kubectl delete ns "$ns" --wait=false' EXIT
k(){ kubectl -n "$ns" "$@"; }
k apply -f - <<YAML
apiVersion: v1
kind: PersistentVolumeClaim
metadata: {name: data}
spec:
  accessModes: [ReadWriteOnce]
  storageClassName: local-path
  resources: {requests: {storage: 10Mi}}
---
apiVersion: v1
kind: Pod
metadata: {name: server}
spec:
  volumes: [{name: data, persistentVolumeClaim: {claimName: data}}]
  containers:
  - name: web
    image: busybox:1.37
    command: [sh, -c, "echo ok >/data/index.html && httpd -f -h /data"]
    volumeMounts: [{name: data, mountPath: /data}]
YAML
k run client --image=busybox:1.37 -- sleep 600
k wait --for=condition=Ready pod/server pod/client --timeout=240s
k get pvc data -o jsonpath='{.status.phase}' | grep Bound
k exec client -- nslookup kubernetes.default.svc.cluster.local
ip=$(k get pod server -o jsonpath='{.status.podIP}')
probe(){ k exec client -- wget -T 3 -qO- "http://$ip"; }
probe | grep ok
k apply -f - <<YAML
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata: {name: deny-all}
spec: {podSelector: {}, policyTypes: [Ingress, Egress]}
YAML
sleep 5
if probe; then exit 1; fi
k delete networkpolicy deny-all
sleep 5
probe | grep ok
for i in {1..30}; do kubectl top nodes && break; sleep 5; done
kubectl top nodes
sudo etcdctl --cacert=/etc/kubernetes/pki/etcd/ca.crt --cert=/etc/kubernetes/pki/etcd/healthcheck-client.crt --key=/etc/kubernetes/pki/etcd/healthcheck-client.key snapshot save "/root/$ns.db"
sudo etcdutl snapshot status "/root/$ns.db"
sudo rm "/root/$ns.db"
REMOTE
if [[ ${PROFILE:-$(cat state/profile 2>/dev/null || true)} == cks || $(cat state/profile 2>/dev/null || true) == cks ]]; then bash scripts/verify-cks.sh; fi
for n in cp w1; do
 bash scripts/ssh.sh "$n" free -m
 virsh -c qemu:///system dommemstat ks-$n
done
free -h
