# Guia de uso do Kubestronaut Lab

Referência rápida para o dia a dia de estudo. O mesmo conteúdo aparece na tela **Guia de uso** do painel web.

## Onde executar cada comando

Os comandos `make` só funcionam dentro do repositório. Fora dele aparece `make: *** Sem regra para processar o alvo`.

| Host Debian (pasta `~/Kubestronaut`) | Dentro da VM `ks-cp` | Host Debian (qualquer pasta) |
|---|---|---|
| `make status` | `kubectl get nodes` | `kubectl get nodes` |
| `make ssh-cp` | `k get pods -A` | `kubectl get pods -A` |
| `make reset` | `helm list -A` | `kubectl top nodes` |
| `make stop` | `k top nodes` | `cat ~/.config/ks-lab/token` |
| `make start` | `crictl ps` | `systemctl --user status ks-web` |

## Começar a estudar

```bash
cd ~/Kubestronaut
make status
make ssh-cp
```

Dentro da VM `ks-cp`:

```bash
k get nodes
k get pods -A
```

Para sair da VM, use `exit`.

## Usar o kubectl no host

O kubectl v1.37.4 está instalado no host, com o contexto `ks-cks` e permissão de administrador do cluster. O kubeconfig fica em `~/.kube/config`, com permissão 600, e nunca vai para o repositório.

```bash
kubectl get nodes
kubectl get pods -A
kubectl top nodes
kubectl cluster-info
```

Trabalhar num namespace de estudo:

```bash
kubectl create namespace estudos
kubectl config set-context --current --namespace=estudos
kubectl apply -f deployment.yaml
kubectl edit deployment nginx
kubectl config set-context --current --namespace=default
```

Depois de trocar de perfil (CKA, CKAD ou CKS), confira a credencial do host antes de usar o kubectl localmente.

## Comandos make testados

```bash
make up PROFILE=cka
make up PROFILE=ckad
make up PROFILE=cks
make verify
make status FORMAT=json
make addons
make addon-on NAME=ingress
make addon-on NAME=gvisor
make addon-on NAME=psa
make addon-off NAME=psa
make stop
make start
make ssh-cp
```

## Restaurar o laboratório

Saia da VM e, no host:

```bash
cd ~/Kubestronaut
make reset
```

O reset volta ao snapshot limpo do perfil ativo e descarta as alterações feitas depois dele. Salve seus exercícios antes.

## Painel web

- Endereço: http://127.0.0.1:8787 (a porta 8080 já estava ocupada).
- Chave de acesso: `cat ~/.config/ks-lab/token`.
- Inicia sozinho no login do usuário.

```bash
systemctl --user status ks-web
systemctl --user restart ks-web
systemctl --user stop ks-web
```

Para atualizar o painel depois de um `git pull`:

```bash
cd ~/Kubestronaut
git pull
make web-install
```

## RAM medida por perfil

| Perfil | Control plane | Worker 1 | RSS total QEMU |
|---|---|---|---|
| CKA | 1.174 MiB | 521 MiB | 3.087 MiB |
| CKAD | 1.225 MiB | 498 MiB | 2.570 MiB |
| CKS | 1.278 MiB | 592 MiB | 2.565 MiB |

Todos os perfis ficaram abaixo do orçamento de 4,5 GiB. A zram de 3.808 MiB economizou cerca de 1,8 GiB de memória física, e a swap em disco `/dev/sda3` foi preservada. Durante os exercícios CKS, feche abas desnecessárias do navegador: ele é o maior consumidor de RAM do host.

## Pendências conhecidas

- `reset`, `worker2-on`, `worker2-off` e `destroy` ainda não foram exercitados de ponta a ponta.
- Audit logging, encryption at rest, ImagePolicyWebhook, kube-bench e WireGuard estão implementados, mas ainda não foram validados um a um.
- No painel, restaurações e trocas de perfil não foram testadas, e a criação de recursos foi validada só por simulação.

## Rotina de simulado (killer.sh)

1. Em cada questão, conecte no nó indicado (`ssh <nó>`) e use `sudo -i` quando precisar de root.
2. Gere o YAML base com `k ... --dry-run=client -o yaml > arquivo.yaml` e edite com o vim.
3. Aplique e confira com `k get`, `k describe` e `k logs`.
4. Volte ao terminal principal com `exit` antes de mudar de nó.
5. Pratique no lab o mesmo tipo de tarefa e depois rode `make reset` para começar limpo.
