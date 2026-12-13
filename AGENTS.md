# Instruções para agentes de código (Codex e afins)

Este arquivo é a especificação de construção do Kubestronaut Lab. Siga-o à risca. O README.md e os arquivos em `docs/` descrevem o comportamento esperado: a implementação deve bater com eles.

## Objetivo

Lab Kubernetes enxuto para treinar CKA, CKAD e CKS, 100% automatizado com Terraform + Ansible + kubeadm, em KVM/libvirt.

## Host de referência (recurso muito limitado)

- Lenovo ThinkCentre M93p Tiny, i7-4765T (8 threads), 8 GiB RAM, SSD 256 GB
- Debian 13 (trixie), kernel 6.12, GNOME/Wayland
- O host usa ~3 GB sozinho. O lab deve caber em ~4,5 GB. Prioridade nº 1: economia de RAM.
- Tudo parametrizado (RAM, vCPU, nº de workers) para escalar para 16 GB depois.

## Regras de trabalho

1. Antes de implementar, AUDITE o host (`virsh list --all`, redes, pools, `free -h`, KVM/VT-x) e apresente um plano. Aguarde aprovação.
2. Não toque em VMs, redes ou pools existentes. Use o prefixo `ks-` em tudo.
3. Não coloque segredos, chaves ou kubeconfig no repositório.
4. Código idempotente: rodar `make up` duas vezes não pode quebrar nada.
5. Implemente por fases (CKA -> CKAD -> CKS), validando cada fase antes da próxima.
6. Documentação em português, sem emojis. Atualize o README (roadmap e tabela de RAM medida) ao concluir cada fase.

## Topologia

| VM     | vCPU | RAM padrão | Disco      | IP             | Liga por padrão |
|--------|------|-----------|------------|----------------|-----------------|
| ks-cp  | 2    | 2048MB    | 15GB thin  | 192.168.160.10 | sim             |
| ks-w1  | 1    | 1536MB    | 15GB thin  | 192.168.160.11 | sim             |
| ks-w2  | 1    | 1536MB    | 15GB thin  | 192.168.160.12 | não             |

- Rede NAT `ks-net` 192.168.160.0/24, IPs fixos; pool `ks-pool`.
- Ubuntu 24.04 cloud image (minimal se viável); discos como linked clones qcow2.
- Terraform com provider `dmacvicar/libvirt` em versão FIXADA (confira a sintaxe: houve breaking changes entre 0.8 e 0.9).
- Cloud-init: hostname, usuário com chave SSH, swap off, qemu-guest-agent.
- Inventário do Ansible gerado a partir dos outputs do Terraform.

## Otimização de memória no host

- KSM persistente e zram como swap do host. Medir e documentar o ganho.

## Base do cluster (roles Ansible separadas)

1. `common`: módulos e sysctl, containerd (SystemdCgroup=true), repositório pkgs.k8s.io, kubeadm/kubelet/kubectl em `k8s_version` (padrão: a versão atual das provas; valide que existe no pkgs.k8s.io), `apt-mark hold`. Desligar snapd, unattended-upgrades e serviços inúteis. Kubelet com reservas e `evictionHard` adequados a 1,5 GB.
2. `control-plane`: `kubeadm init`, kubeconfig do usuário. CNI pela variável `cni`: `calico` (padrão) ou `cilium` (perfil CKS).
3. `workers`: join com token dinâmico; `ks-w2` só entra quando ligado.
4. `tools` (no ks-cp): crictl, etcdctl + etcdutl (mesma versão do etcd do cluster), helm, bash-completion, alias `k` com completion, `~/.vimrc` (tabstop=2, expandtab, shiftwidth=2), podman (CKAD).

## Add-ons sob demanda (cada um liga e desliga sozinho)

- Base: local-path-provisioner, metrics-server (`--kubelet-insecure-tls`), CRDs do Gateway API, ingress controller leve (1 réplica, limits baixos).
- CKS (confira antes o currículo atual em github.com/cncf/curriculum): Falco (modern eBPF, só nos workers), trivy + SBOM, kube-bench (Job), perfis AppArmor e seccomp, gVisor/runsc + RuntimeClass, audit logging (toggle), encryption at rest do etcd (toggle), ImagePolicyWebhook de exemplo (toggle), Pod Security Admission, Cilium com criptografia pod-to-pod.

## Perfis

- `cka`: cp + w1, calico, add-ons base
- `ckad`: cp + w1, calico, add-ons base + podman
- `cks`: cp + w1, cilium, ferramentas CKS instaladas e desligadas

Cada perfil tem seu snapshot `clean`, criado após a validação.

## Makefile (interface única, ver docs/administracao.md)

`up PROFILE=`, `reset`, `worker2-on`, `worker2-off`, `addon-on NAME=`, `addon-off NAME=`, `addons`, `stop`, `start`, `ssh-cp`, `ssh-w1`, `ssh-w2`, `status` (com `FORMAT=json` gravando `state/status.json`), `destroy` (só recursos `ks-*`, com confirmação).

## Validação (`scripts/verify.sh`, por perfil)

- Nodes Ready; CoreDNS ok; `nslookup kubernetes.default.svc.cluster.local` dentro de um pod
- PVC com local-path fica Bound; `k top nodes` funciona; `etcdctl snapshot save` funciona
- NetworkPolicy deny-all bloqueia tráfego
- CKS: Falco alerta ao abrir shell num pod; trivy escaneia imagem; pod com RuntimeClass gvisor sobe; perfil AppArmor aparece no pod
- Ao final, mostrar consumo real: `free -m` nas VMs, `virsh dommemstat` e `free -h` do host

## Fora de escopo por agora

Painel web. Apenas garanta que `make status FORMAT=json` produza o JSON para uso futuro.
