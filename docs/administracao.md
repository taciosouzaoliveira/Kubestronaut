# Administração do lab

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
