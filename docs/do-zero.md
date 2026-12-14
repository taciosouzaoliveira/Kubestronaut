# Construindo o lab do zero

Guia passo a passo para quem tem só a máquina com Debian 13 recém-instalado. Ao final, você terá o cluster no ar e o painel web funcionando.

Tudo roda **no host**, como usuário comum. Usamos `sudo` só onde indicado.

O guia tem duas partes:

- **Parte 1, mão na massa:** os comandos para subir o lab na sua máquina.
- **Parte 2, por dentro:** como o lab foi construído, camada por camada, na mesma ordem em que foi feito no host de referência. Serve para entender, adaptar ou montar o seu do jeito que quiser.

# Parte 1: mão na massa

## 1. Conferir a virtualização

As VMs precisam de VT-x (Intel) ou AMD-V (AMD) ativado na BIOS.

```bash
grep -cE 'vmx|svm' /proc/cpuinfo
```

O resultado precisa ser maior que zero. Se der `0`, entre na BIOS e ative **Intel Virtualization Technology** (ou **SVM** na AMD).

## 2. Instalar KVM, libvirt e utilitários

```bash
sudo apt update
sudo apt install -y qemu-system-x86 qemu-utils libvirt-daemon-system libvirt-clients \
  xorriso make git curl gnupg python3 openssh-client
```

Depois, confira se `/dev/kvm` existe:

```bash
ls -l /dev/kvm
```

## 3. Dar permissão ao seu usuário

```bash
sudo usermod -aG libvirt,kvm "$USER"
```

Saia da sessão e entre de novo, para o grupo valer. Para testar, o comando abaixo deve listar as VMs (vazio por enquanto) sem pedir senha:

```bash
virsh -c qemu:///system list --all
```

## 4. Baixar o projeto

```bash
git clone https://github.com/taciosouzaoliveira/Kubestronaut.git
cd Kubestronaut
```

## 5. Preparar o host

O script instala Terraform (repositório oficial da HashiCorp) e Ansible, e ativa duas otimizações de memória: **KSM**, que deduplica páginas iguais entre as VMs, e **zram**, uma swap comprimida em RAM.

```bash
sudo bash scripts/ks-host.sh
```

Ao final, ele mostra as versões do Terraform e do Ansible, a swap ativa e o `free -m`.

## 6. Subir o cluster

```bash
make up PROFILE=cka
```

Na primeira vez, o comando:

1. gera uma chave SSH exclusiva em `state/` (ignorada pelo Git);
2. baixa a imagem cloud do Ubuntu 24.04 minimal e confere o SHA256;
3. cria rede, pool, discos e VMs com o Terraform;
4. configura o Kubernetes com Ansible e kubeadm;
5. valida o cluster com `scripts/verify.sh`;
6. tira o snapshot `clean`, usado pelo `make reset`.

Os outros perfis são `ckad` e `cks`. Para trocar de perfil, apague o cluster antes com `make destroy`.

## 7. Testar

```bash
make ssh-cp
kubectl get nodes
```

Os nodes `ks-cp` e `ks-w1` devem aparecer como `Ready`. O `ks-w2` fica desligado para poupar RAM. Ligue-o com `make worker2-on` quando precisar.

## 8. Painel web (opcional)

O painel precisa do Go 1.24.4 ou superior.

```bash
sudo apt install -y golang
go version
make web-install
```

Abra `http://127.0.0.1:8787` no navegador do próprio host. Para ver a chave de acesso:

```bash
cat ~/.config/ks-lab/token
```

Não compartilhe essa chave e não exponha a porta na rede. Detalhes em [painel.md](painel.md).

## Problemas comuns

| Sintoma | Causa provável | Solução |
|---|---|---|
| `/dev/kvm` não existe | Virtualização desligada | Ativar VT-x/AMD-V na BIOS |
| `permission denied` no `qemu:///system` | Usuário fora do grupo | `usermod -aG libvirt,kvm`, sair e entrar de novo |
| `make up` falha no download da imagem | Sem internet ou checksum diferente | Apagar `state/ks-download.img` e repetir |
| Troca de perfil recusada | O lab exige um cluster limpo | `make destroy` e depois `make up PROFILE=...` |
| Host sem memória | Pouca RAM livre | `make stop`, fechar o navegador ou desligar o `ks-w2` |

# Parte 2: como o lab foi construído por dentro

O lab foi montado em fases, e cada fase só começou depois que a anterior estava validada. A ordem abaixo é a mesma usada no host de referência (Lenovo ThinkCentre M93p Tiny, i7-4765T, 8 GiB de RAM, Debian 13).

```text
Fase 0  host       KVM + libvirt, Terraform, Ansible, KSM, zram
Fase 1  CKA        VMs, cloud-init, kubeadm, Calico, add-ons, snapshot
Fase 2  CKAD       Podman sem root sobre o perfil CKA
Fase 3  CKS        Cilium e ferramentas de segurança sob demanda
Fase 4  painel     interface web local em cima do make status
```

## Fase 0: auditar e preparar o host

Antes de criar qualquer coisa, audite a máquina. Assim nada que já existe é tocado:

```bash
virsh -c qemu:///system list --all
virsh -c qemu:///system net-list --all
virsh -c qemu:///system pool-list --all
free -h
```

Regra de ouro do projeto: **tudo do lab leva o prefixo `ks-`** (VMs, rede, pool, snapshots). Com isso, o `make destroy` apaga só o que é do lab.

Com o host limpo, entram duas otimizações de memória (`scripts/ks-host.sh`):

- **KSM** (Kernel Samepage Merging): as três VMs rodam o mesmo Ubuntu, então muitas páginas de memória são idênticas. O kernel junta essas páginas em uma só.
- **zram**: swap comprimida dentro da própria RAM, com prioridade maior que a swap em disco. Em vez de ir para o SSD, a memória fria é comprimida (no host de referência, 3,1 GiB couberam em 1,2 GiB).

## Fase 1: as VMs com Terraform

Todo o hardware virtual está em `terraform/main.tf`, com o provider `dmacvicar/libvirt` **fixado na versão 0.8.3**. A versão é fixada porque houve mudanças incompatíveis entre a 0.8 e a 0.9.

O Terraform cria, nesta ordem:

1. **Pool `ks-pool`**: o diretório onde ficam os discos.
2. **Rede `ks-net`**: NAT em `192.168.160.0/24`, sem DHCP. Cada VM tem IP fixo (`.10`, `.11`, `.12`).
3. **Imagem base**: o Ubuntu 24.04 minimal baixado e conferido por SHA256 no `scripts/provision.sh`.
4. **Discos como linked clones**: cada VM tem um qcow2 que aponta para a imagem base e grava só o que muda. Três VMs ocupam pouco mais que uma.
5. **Disco cloud-init** de cada VM.
6. **As VMs**, com `cpu host-passthrough` para o desempenho ser o do processador real.

A RAM e a vCPU são variáveis (`cp_ram`, `worker_ram`, `cp_cpu`, `worker_cpu`, `workers`). O `ks-w2` é criado, mas só fica ligado quando `workers = 2`.

### cloud-init: a VM nasce pronta

No primeiro boot, cada VM lê o seu disco cloud-init e já sai configurada:

- hostname (`ks-cp`, `ks-w1`, `ks-w2`);
- usuário `student` com sudo e a chave SSH pública gerada em `state/`;
- swap desligada (exigência do kubelet);
- `qemu-guest-agent` e `python3`, que o Ansible usa.

O Terraform também gera o **inventário do Ansible** como output, então ninguém digita IP na mão.

## Fase 1: o Kubernetes com Ansible e kubeadm

O `ansible/site.yml` espera o cloud-init terminar em todas as VMs e aplica quatro roles:

| Role | Onde roda | O que faz |
|---|---|---|
| `common` | todas | módulos `overlay` e `br_netfilter`, sysctl de rede, containerd com `SystemdCgroup=true`, repositório pkgs.k8s.io, kubeadm/kubelet/kubectl travados com `apt-mark hold`, snapd e unattended-upgrades desligados |
| `control-plane` | ks-cp | `kubeadm init` com reservas de memória do kubelet e `evictionHard` ajustados para nodes pequenos, kubeconfig do usuário `student` e a CNI escolhida |
| `tools` | ks-cp | crictl, etcdctl e etcdutl na versão do etcd do cluster, helm, alias `k` com autocompletar, `.vimrc` com indentação de 2 espaços, podman |
| `workers` | ks-w1, ks-w2 | gera um token de join temporário no ks-cp e faz o `kubeadm join` |

Depois do Ansible, o `scripts/configure.sh` liga os add-ons base: local-path-provisioner, metrics-server, CRDs do Gateway API e um ingress leve.

### Validar antes de confiar

O `scripts/verify.sh` só aprova o cluster se tudo funcionar de verdade:

- nodes Ready e CoreDNS respondendo (`nslookup` de dentro de um pod);
- PVC com local-path ficando Bound;
- `kubectl top nodes` funcionando;
- `etcdctl snapshot save` funcionando;
- NetworkPolicy deny-all bloqueando o tráfego.

### Snapshot: o botão de desfazer

Aprovado o cluster, o `scripts/lab.sh` desliga as VMs e cria um snapshot `ks-cka-clean` de cada uma. É isso que faz o `make reset` funcionar: você quebra o kubelet, apaga o etcd, bagunça os manifests e, em segundos, volta tudo ao estado limpo.

## Fase 2: perfil CKAD

O CKAD reaproveita os discos do CKA e acrescenta a validação de build de imagem com **Podman sem root**: cria um Containerfile mínimo, faz o build, confere a imagem e apaga. No fim, um snapshot próprio, `ks-ckad-clean`.

## Fase 3: perfil CKS

O CKS usa outro conjunto de discos (`ks-*-cks.qcow2`) e troca a CNI para o **Cilium**, que permite criptografia entre pods. As ferramentas da prova ficam instaladas, mas **desligadas**, porque cada uma consome RAM:

Falco (eBPF), trivy e SBOM, kube-bench, AppArmor, seccomp, gVisor com RuntimeClass, audit log, encryption at rest do etcd, ImagePolicyWebhook e Pod Security Admission.

Cada uma liga e desliga com `make addon-on NAME=...` e `make addon-off NAME=...`. A validação do perfil confere que o Falco alerta ao abrir um shell num pod, que o trivy escaneia uma imagem, que um pod sobe com gVisor e que o perfil AppArmor aparece no pod.

## Fase 4: painel web

Com o lab estável, o painel (`web/`, em Go) foi construído **em cima** do que já existia. Ele não tem lógica própria de infraestrutura: lê o `make status FORMAT=json` e chama os mesmos alvos do Makefile. O terminal SSH usa xterm.js com a mesma chave do lab. Ele escuta só em `127.0.0.1`, exige a chave de acesso e consome cerca de 11 MiB.

## Construindo o seu com um agente de IA

O lab de referência foi construído com um agente de código (Codex) seguindo a especificação em [AGENTS.md](../AGENTS.md). Se quiser adaptar para a sua máquina, o método que funcionou foi:

1. **Escrever a especificação antes do código:** hardware, limite de RAM, topologia, versões fixadas, regras (prefixo `ks-`, nada de segredos no repositório, código idempotente).
2. **Exigir auditoria primeiro:** o agente inspeciona o host e apresenta um plano. Só depois da sua aprovação ele cria algo.
3. **Uma fase por vez, com validação:** só avance quando o `verify.sh` daquela fase passar.
4. **Medir:** anote a RAM antes e depois de cada fase. As tabelas do README vieram disso.
5. **Revisar cada commit:** confira se não entrou chave, token ou kubeconfig.

Ajuste o AGENTS.md para o seu hardware (RAM, CPU, disco e faixa de IP) e entregue ao agente.

Próximo passo: o [guia de administração](administracao.md).
