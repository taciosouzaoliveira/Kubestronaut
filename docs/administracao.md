# Administração do lab

O [painel local](painel.md) também oferece controles pelo navegador do host.

Guia de operação do dia a dia. Todos os comandos rodam **no host**, na raiz do repositório.

## Ciclo de vida

| Ação                        | Comando                         |
|-----------------------------|---------------------------------|
| Criar o cluster             | `make up PROFILE=cka`           |
| Ver o estado                | `make status`                   |
| Desligar (libera a RAM)     | `make stop`                     |
| Religar                     | `make start`                    |
| Voltar ao estado limpo      | `make reset`                    |
| Apagar tudo do lab          | `make destroy`                  |

`make destroy` remove apenas recursos com o prefixo `ks-` (VMs, rede `ks-net`, pool `ks-pool`). Outras VMs do host não são tocadas.

## Trocar de perfil

Para avançar do CKA ao CKAD, execute `make up PROFILE=ckad`. O snapshot anterior é preservado. A validação cria uma imagem local de teste com Podman sem root, confere sua existência e remove a imagem de teste.

Cada perfil tem seu próprio snapshot `clean`.

```bash
make destroy
make up PROFILE=cks
```

## Snapshots

O snapshot `clean` é criado automaticamente ao final do `make up`, depois que `scripts/verify.sh` aprova o cluster.

Use o `make reset` sempre que:

- quebrar um componente de propósito (kubelet, etcd, manifests estáticos);
- terminar um exercício e quiser partir do zero;
- o cluster ficar em um estado que você não entende.

## Segundo worker

O `ks-w2` fica desligado para economizar RAM. Ligue-o só quando o exercício pedir mais de um worker (drain, cordon, affinity, DaemonSet, topology spread).

```bash
make worker2-on    # liga a VM e faz o join
make worker2-off   # drain, remove do cluster e desliga a VM
```

## Add-ons

```bash
make addons                    # lista e mostra o estado
make addon-on NAME=falco       # liga
make addon-off NAME=falco      # desliga e libera recursos
```

Regra de ouro em host com 8 GiB: **um add-on pesado por vez** (Falco, ingress, Cilium com criptografia).

## Acesso

```bash
make ssh-cp
make ssh-w1
make ssh-w2
```

No `ks-cp` já existem: alias `k` com autocompletar, `crictl`, `etcdctl`, `etcdutl`, `helm` e um `~/.vimrc` com indentação de 2 espaços, igual ao ambiente da prova.

## Estado para painéis

```bash
make status FORMAT=json
```

Grava `state/status.json` com VMs ligadas, RAM por VM e do host, perfil ativo, add-ons ligados, snapshot atual e nodes Ready. O arquivo é ignorado pelo git.

## Troubleshooting rápido

| Sintoma                                   | Verifique                                                    |
|-------------------------------------------|--------------------------------------------------------------|
| `make up` falha ao criar a VM             | `virsh net-list --all`, `virsh pool-list --all`, VT-x na BIOS |
| Node fica `NotReady`                      | Pods do CNI em `kube-system`, `journalctl -u kubelet` no node |
| Pods com `OOMKilled` ou `Evicted`         | `make status`; desligue add-ons ou o `ks-w2`                  |
| Host lento                                | Feche o navegador, confira KSM e zram, use `make stop`        |
| Cluster em estado estranho                | `make reset`                                                  |

## Perfil CKS

A partir do CKA ou CKAD, `make up PROFILE=cks` desliga os nodes e conecta clones próprios do CKS. Os discos Calico permanecem no pool. O cluster CKS usa Cilium com IPAM do Kubernetes. Para voltar ao snapshot do perfil ativo, use `make reset`. A restauração descarta alterações posteriores ao snapshot.

Use `make addon-on NAME=...` e `make addon-off NAME=...`. O estado dos controles CKS no JSON registra o último comando concluído. Alterações manuais dentro da VM não atualizam esse registro.

| NAME | Comportamento |
|---|---|
| falco | DaemonSet nos workers com modern eBPF |
| trivy | Instala o CLI sob demanda. Sem daemon residente |
| sbom | Gera ~/ks-sbom.json no control plane em CycloneDX |
| kube-bench | Job no namespace ks-bench |
| gvisor | Instala runsc nos workers ativos e publica a RuntimeClass gvisor |
| apparmor | Perfil local ks-lab nos workers ativos |
| seccomp | Perfil Localhost ks-lab.json nos workers ativos |
| audit | Registra metadados de acessos a Secrets e ConfigMaps no log do apiserver |
| encryption | Regrava Secrets com criptografia em repouso. Ao desligar, regrava em claro e conserva a chave local para leitura |
| image-policy | Exemplo de ImagePolicyWebhook em https://127.0.0.1:9443/review. Sem servidor de decisão, permite requisições por padrão |
| psa | Aplica o nível restricted no namespace ks-psa |
| wireguard | Criptografia entre nodes com Cilium |

Os controles do apiserver reiniciam o pod estático. Evite mudanças simultâneas. O perfil AppArmor e o seccomp servem para exercícios. Desative-os após remover os pods que os usam. Desligar os CLIs preserva os binários e relatórios locais.
