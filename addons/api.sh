#!/bin/bash
set -euo pipefail
umask 077
export KUBECONFIG=/etc/kubernetes/admin.conf
manifest=/etc/kubernetes/manifests/kube-apiserver.yaml
dir=/etc/kubernetes/pki/ks
mkdir -p "$dir"
cd "$dir"
action=$1
case $2 in
 audit)
  flag=audit-policy-file
  cat >audit.yaml <<'YAML'
apiVersion: audit.k8s.io/v1
kind: Policy
rules:
- level: Metadata
  resources:
  - group: ""
    resources: ["secrets", "configmaps"]
YAML
  args="    - --audit-policy-file=$dir/audit.yaml\n    - --audit-log-path=-";;
 encryption)
  flag=encryption-provider-config
  test -s key || openssl rand -base64 32 >key
  aes='{"aescbc":{"keys":[{"name":"ks","secret":"'$(cat key)'"}]}}'
  identity='{"identity":{}}'
  providers="$aes,$identity"
  if [[ $action == off ]]; then providers="$identity,$aes"; fi
  echo '{"apiVersion":"apiserver.config.k8s.io/v1","kind":"EncryptionConfiguration","resources":[{"resources":["secrets"],"providers":['"$providers"']}]}' >"encryption-$action.json"
  args="    - --encryption-provider-config=$dir/encryption-$action.json";;
 image-policy)
  flag=admission-control-config-file
  cat >webhook.yaml <<'YAML'
apiVersion: v1
kind: Config
clusters:
- name: example
  cluster:
    server: https://127.0.0.1:9443/review
contexts:
- name: example
  context: {cluster: example, user: example}
current-context: example
users:
- name: example
  user: {}
YAML
  cat >admission.yaml <<YAML
apiVersion: apiserver.config.k8s.io/v1
kind: AdmissionConfiguration
plugins:
- name: ImagePolicyWebhook
  configuration:
    imagePolicy:
      kubeConfigFile: $dir/webhook.yaml
      allowTTL: 5
      denyTTL: 5
      retryBackoff: 500
      defaultAllow: true
YAML
  args="    - --admission-control-config-file=$dir/admission.yaml";;
 *) exit 2;;
esac
cp "$manifest" before.yaml
sed "/--$flag=/d" before.yaml >next.yaml
if [[ $2 == audit ]]; then sed -i '/--audit-log-path=-$/d' next.yaml; fi
if [[ $2 == image-policy ]]; then
 sed -i 's/,ImagePolicyWebhook//g' next.yaml
 if [[ $action == on ]]; then sed -i '/--enable-admission-plugins=/s/$/,ImagePolicyWebhook/' next.yaml; fi
fi
if [[ $action == on || $2 == encryption ]]; then sed -i "/^    - kube-apiserver$/a $args" next.yaml; fi
if ! cmp -s next.yaml before.yaml; then
 grep -q 'kube-apiserver' next.yaml
 if [[ $action == on ]]; then grep -q -- "--$flag=" next.yaml; fi
 old=$(crictl ps -q --name kube-apiserver)
 mv next.yaml "$manifest"
 for i in {1..90}; do
  new=$(crictl ps -q --name kube-apiserver)
  if [[ -n $new && $new != "$old" ]] && kubectl --request-timeout=3s get --raw=/readyz >/dev/null 2>&1; then break; fi
  sleep 2
 done
 if [[ -z $new || $new == "$old" ]] || ! kubectl get --raw=/readyz; then
  cp before.yaml "$manifest"
  exit 1
 fi
fi
if [[ $2 == encryption ]]; then kubectl get secrets -A -o json | kubectl replace -f - >/dev/null; fi
