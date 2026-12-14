# Construindo o lab do zero

Guia passo a passo para quem tem só a máquina com Debian 13 recém-instalado. Ao final, você terá o cluster no ar e o painel web funcionando.

Tudo roda **no host**, como usuário comum. Usamos `sudo` só onde indicado.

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

Próximo passo: o [guia de administração](administracao.md).
