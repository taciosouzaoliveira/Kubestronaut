# Kubestronaut Lab

Laboratório Kubernetes enxuto e 100% automatizado para treinar as provas práticas da trilha **Kubestronaut** da CNCF/Linux Foundation: **CKA**, **CKAD** e **CKS**.

O cluster é criado com **Terraform** (VMs em KVM/libvirt), configurado com **Ansible** e inicializado com **kubeadm**. Tudo foi pensado para rodar em hardware modesto: o host de referência tem apenas **8 GiB de RAM**.

![Status](https://img.shields.io/badge/status-funcional-brightgreen)
![Kubernetes](https://img.shields.io/badge/kubernetes-kubeadm-326CE5?logo=kubernetes&logoColor=white)
![Terraform](https://img.shields.io/badge/IaC-Terraform-7B42BC?logo=terraform&logoColor=white)
![Ansible](https://img.shields.io/badge/config-Ansible-EE0000?logo=ansible&logoColor=white)
![KVM](https://img.shields.io/badge/virtualiza%C3%A7%C3%A3o-KVM%20%2F%20libvirt-FCC624?logo=linux&logoColor=black)
![License](https://img.shields.io/badge/licen%C3%A7a-MIT-green)

![Demonstração do painel: login, início do cluster, workers sob demanda e terminal SSH](docs/img/demo.gif)

---

## Por que este projeto existe

As provas da trilha Kubestronaut são 100% práticas, feitas no terminal. Treinar exige um cluster de verdade, que você possa quebrar e restaurar à vontade, sem pagar nuvem e sem precisar de uma máquina potente.

Este lab resolve isso com quatro ideias:

1. **Um comando para subir tudo:** `make up PROFILE=cka`.
2. **Um comando para desfazer qualquer estrago:** `make reset` volta as VMs para um snapshot limpo em segundos.
3. **RAM mínima:** os add-ons pesados ficam desligados e só sobem quando o exercício pede.
4. **Perfis por prova:** CKA, CKAD e CKS, cada um com as ferramentas que o currículo cobra.

## Arquitetura

```mermaid
flowchart LR
    subgraph HOST["Host: Debian 13 + KVM/libvirt (8 GiB RAM)"]
        TF["Terraform<br/>(provider libvirt)"]
        AN["Ansible"]
        MK["Makefile"]
        subgraph NET["Rede NAT ks-net 192.168.160.0/24"]
            CP["ks-cp<br/>control plane<br/>2 vCPU / 2 GB<br/>.10"]
            W1["ks-w1<br/>worker<br/>1 vCPU / 1,5 GB<br/>.11"]
            W2["ks-w2<br/>worker (sob demanda)<br/>1 vCPU / 1,5 GB<br/>.12"]
        end
    end
    MK --> TF --> NET
    MK --> AN --> CP
    AN --> W1
    AN --> W2
    CP --- W1
    CP --- W2
```

| VM     | Papel          | vCPU | RAM padrão | Disco            | IP             | Liga por padrão |
|--------|----------------|------|------------|------------------|----------------|-----------------|
| ks-cp  | control plane  | 2    | 2048 MB    | 15 GB (thin)     | 192.168.160.10 | sim             |
| ks-w1  | worker         | 1    | 1536 MB    | 15 GB (thin)     | 192.168.160.11 | sim             |
| ks-w2  | worker         | 1    | 1536 MB    | 15 GB (thin)     | 192.168.160.12 | não             |

Os valores são variáveis. Com mais RAM no host, basta ajustá-los (veja [docs/escalar.md](docs/escalar.md)).

## Perfis

| Perfil | Nodes padrão | CNI    | O que vem pronto                                                                 |
|--------|--------------|--------|----------------------------------------------------------------------------------|
| `cka`  | cp + w1      | Calico | local-path-provisioner, metrics-server, CRDs do Gateway API, etcdctl/etcdutl, crictl, helm |
| `ckad` | cp + w1      | Calico | tudo do `cka` + podman para build de imagens                                      |
| `cks`  | cp + w1      | Cilium | ferramentas de segurança instaladas e desligadas, prontas para ligar sob demanda  |

### Add-ons de segurança (perfil CKS, sob demanda)

Falco (eBPF), trivy e SBOM, kube-bench, perfis AppArmor e seccomp, gVisor (`runsc`) com RuntimeClass, audit logging do kube-apiserver, encryption at rest do etcd, ImagePolicyWebhook, Pod Security Admission e criptografia pod-to-pod com Cilium.

## Requisitos do host

- CPU com virtualização (VT-x/AMD-V) ativada na BIOS
- Debian 13 (testado) ou outra distro com KVM/libvirt
- 8 GiB de RAM no mínimo (16 GiB recomendados para usar os 3 nodes juntos)
- ~30 GB livres em disco
- Terraform, Ansible, make e uma chave SSH

## Início rápido

Primeira vez? Siga o guia [Construindo o lab do zero](docs/do-zero.md), que parte de um Debian 13 recém-instalado: virtualização, KVM, permissões, preparação do host, cluster e painel.

O host de referência usa Kubernetes 1.37.4 nas VMs, Terraform 1.17.3 e o provider libvirt 0.8.3. Instale também `xorriso` ou `mkisofs`. O acesso é por uma chave exclusiva gerada em `state/`, ignorada pelo Git. Não remova esse diretório enquanto o laboratório existir.

```bash
git clone https://github.com/taciosouzaoliveira/Kubestronaut.git
cd Kubestronaut
make up PROFILE=cka      # provisiona, configura, valida e cria o snapshot "clean"
make ssh-cp              # entra no control plane
kubectl get nodes
```

## Administração do lab

O [painel web local](http://127.0.0.1:8787) administra o lab no navegador do host. Consulte a chave com `cat ~/.config/ks-lab/token`. Para instalar ou atualizar, use `make web-install`. Veja o [guia do painel](docs/painel.md) e o [guia de uso](docs/guia-uso.md), com os comandos do dia a dia, onde executar cada um e a RAM medida.

| Visão geral | Terminal SSH no navegador |
|---|---|
| ![Visão geral do painel com 2 de 3 nós prontos](docs/img/painel-visao-geral.png) | ![Terminal SSH no painel com kubectl get ns e get nodes](docs/img/painel-terminal-ssh.png) |

Na validação no Debian, o serviço systemd do painel usou 11 MiB após os testes e atingiu 30,8 MiB de pico. A medição exclui o navegador, as VMs e a compilação.

| Comando                           | O que faz                                                   |
|-----------------------------------|-------------------------------------------------------------|
| `make up PROFILE=cka\|ckad\|cks`  | Cria e configura o cluster, valida e tira o snapshot `clean` |
| `make reset`                      | Volta todas as VMs para o snapshot `clean` do perfil atual   |
| `make worker2-on` / `worker2-off` | Liga/desliga o segundo worker (join e drain automáticos)     |
| `make addon-on NAME=falco`        | Liga um add-on                                               |
| `make addon-off NAME=falco`       | Desliga um add-on e libera a RAM                             |
| `make addons`                     | Lista os add-ons e seus estados                              |
| `make stop` / `make start`        | Desliga/liga as VMs                                          |
| `make ssh-cp` / `ssh-w1` / `ssh-w2` | Acesso SSH aos nodes                                       |
| `make status`                     | Nodes, pods do kube-system e consumo de RAM                  |
| `make status FORMAT=json`         | Mesmo estado em `state/status.json`, para painéis            |
| `make destroy`                    | Remove somente os recursos `ks-*` (pede confirmação)          |

Guia completo: [docs/administracao.md](docs/administracao.md).

## Fluxo de estudo recomendado

1. `make up PROFILE=cka`
2. Resolva o exercício (por exemplo: quebre o kubelet, restaure um snapshot do etcd, crie uma NetworkPolicy).
3. Valide o resultado.
4. `make reset` e parta para o próximo exercício.

## Otimizações de memória

- Discos das VMs como linked clones qcow2 (uma imagem base compartilhada)
- KSM no host: páginas de memória iguais entre as VMs são deduplicadas
- zram como swap do host
- Serviços desnecessários desligados nas VMs (snapd, unattended-upgrades)
- Reservas do kubelet e `evictionHard` ajustados para nodes de 1,5 GB
- Add-ons pesados desligados por padrão

| Fase ou perfil | Host usado (MiB) | Disponível (MiB) |
|---|---:|---:|
| Antes da preparação | 3982 | 3634 |
| Fase 0, sem VMs | 3866 | 3749 |
| CKA | 6818 | 797 |
| CKAD | 6,6 GiB (aprox. 6758) | 878 |
| CKS | 6,2 GiB (aprox. 6349) | aprox. 1331 |

No Debian 13, execute `sudo bash scripts/ks-host.sh`. KSM ativo e zram de 3808 MiB com prioridade 100. A swap em /dev/sda3 permanece ativa. A zram ainda estava vazia e a diferença entre leituras não mede o ganho do KSM.

| Perfil | ks-cp usado (MiB) | ks-w1 usado (MiB) | RSS QEMU total (MiB) |
|---|---:|---:|---:|
| CKA | 1174 | 521 | 3087 |
| CKAD | 1225 | 498 | 2570 |
| CKS | 1278 | 592 | 2565 |

Leituras de `free -m` e `virsh dommemstat` após os testes, com pequenas diferenças de horário. No CKA, KSM compartilhou 1218 páginas adicionais (4,8 MiB brutos). A zram armazenou 3145 MiB em 1264 MiB físicos, economia de cerca de 1881 MiB no host inteiro.

## Estrutura do repositório

```text
.
├── terraform/          # VMs, rede, pool e cloud-init (libvirt)
├── ansible/
│   ├── roles/          # common, control-plane, workers, tools, addons
│   └── inventory/      # gerado a partir dos outputs do Terraform
├── addons/             # manifests e scripts de cada add-on
├── scripts/            # verify.sh, snapshots, status
├── docs/               # guia do zero, administração, painel, guia de uso, escala
├── web/                # painel web local (Go + xterm.js)
├── state/              # status.json (ignorado pelo git)
└── Makefile
```

## Roadmap

- [x] Planejamento e arquitetura
- [x] Fase 0 — preparação do host
- [x] Fase 1: base do cluster (perfil CKA) com snapshots e validação
- [x] Fase 2: perfil CKAD
- [x] Fase 3: perfil CKS e add-ons de segurança
- [x] Medição de RAM por perfil publicada no README
- [x] Fase 4 — painel web local integrado ao status.json
- [ ] Versão distribuída em múltiplas máquinas físicas

## Trilha Kubestronaut

| Certificação | Tipo     | Coberta por este lab |
|--------------|----------|----------------------|
| KCNA         | teórica  | -                    |
| KCSA         | teórica  | -                    |
| CKA          | prática  | perfil `cka`         |
| CKAD         | prática  | perfil `ckad`        |
| CKS          | prática  | perfil `cks`         |

## Autor

**Tácio Souza** · Palmeira dos Índios - AL

DevOps & Cloud Engineer, fundador da Kurumin Tecnologia e autor de *Kubernetes do Zero à CKA*.

- GitHub: [@taciosouzaoliveira](https://github.com/taciosouzaoliveira)
- Contato: contato@kurumintecnologia.com.br

## Licença

Distribuído sob a licença MIT. Veja [LICENSE](LICENSE).

---

Este projeto não tem vínculo oficial com a CNCF nem com a Linux Foundation. Kubernetes e Kubestronaut são marcas de seus respectivos donos.
