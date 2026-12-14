# Painel local do Kubestronaut

Abra [o painel](http://127.0.0.1:8787) no navegador do host Debian. A porta 8080 já estava ocupada neste host. Use o endereço numérico indicado, pois o servidor valida o host e a origem.

Para consultar a chave no terminal do próprio usuário, execute de qualquer pasta

```bash
cat ~/.config/ks-lab/token
```

Cole a chave na tela de entrada. Ela permite administração e SSH nas VMs. Não compartilhe a chave, não encaminhe a porta e não publique o painel em proxy ou túnel. Uma nova entrada invalida a sessão anterior. A sessão dura oito horas. O botão Sair encerra os terminais. Os comandos do terminal não passam pelas confirmações dos formulários.

## Serviço

A instalação requer Go 1.24.4 ou posterior, Python 3, acesso a qemu:///system e o lab provisionado. O binário inclui a interface e funciona com o usuário do lab. O serviço inicia no login desse usuário. Para instalar ou recompilar depois de alterar Go, HTML, CSS ou JavaScript, execute

```bash
cd ~/Kubestronaut
make web-install
```

Para administrar de qualquer pasta

```bash
systemctl --user status ks-web
systemctl --user stop ks-web
systemctl --user start ks-web
journalctl --user -u ks-web -n 40
```

Na raiz do projeto, `make web` inicia o serviço instalado e `make web-stop` o interrompe. Aguarde o término de operações antes de reiniciar ou interromper o serviço. Para trocar a chave, pare o serviço, mova o arquivo de chave para um local privado e inicie novamente. Uma nova chave será gerada.

## Operação

- **Visão geral** consulta `make status FORMAT=json`, CPU, KSM e zram. A atualização padrão é a cada 30 segundos enquanto a aba está visível. O intervalo pode ser alterado em Configurações. RSS é a memória residente dos processos QEMU no host.
- **Máquinas** controla somente ks-cp, ks-w1 e ks-w2. O segundo worker usa os comandos de join e drain. A parada individual de ks-w1 solicita desligamento sem drain. O botão Iniciar usa o número de workers do Terraform.
- **Kubernetes** lista namespaces, pods, deployments e serviços. Os formulários permitem criar e excluir namespaces, criar, escalar e excluir deployments, expor um deployment como ClusterIP e remover serviços. A porta de destino é igual à porta do serviço. As réplicas variam de zero a cinco. A tela de logs consulta até 150 linhas por contêiner e limita a saída total. Os formulários protegem os namespaces de infraestrutura com prefixos kube-, ks- e local-path-. Crie exercícios em um namespace como `estudos`.
- **Perfis e snapshots** oferece os perfis com snapshot limpo nas três VMs. Trocar restaura os snapshots de destino, descartando alterações nos respectivos discos. CKA e CKAD compartilham discos. CKS usa outro conjunto. O painel verifica os caminhos antes da troca. A restauração é sequencial e pode parar parcialmente em caso de erro. Nesse caso, confira os snapshots e os discos antes de voltar a iniciar as VMs. A troca não substitui o kubeconfig do host. O painel usa o kubectl da VM via SSH. Após trocar de cluster, confira a credencial do host antes de usar kubectl localmente.
- **Add-ons** usa os alvos do Makefile. Os controles CKS refletem o último comando registrado. Mudanças manuais podem deixar os indicadores desatualizados.
- **Terminal SSH** abre uma sessão como student, em 80 por 24, com até três conexões. A sessão encerra após 20 minutos sem entrada. A chave do host SSH precisa estar registrada em `state/ks-known`.
- **Guia de uso** reúne onde executar cada comando, o kubectl no host, os alvos make testados, a RAM medida por perfil e as pendências. A versão em texto está em [guia-uso.md](guia-uso.md).
- **Histórico** conserva até 80 eventos locais em `state/ks-history.json`. O painel aceita uma operação administrativa por vez. Não execute ações concorrentes por Make ou SSH.

## Manutenção

O navegador usa xterm.js 5.5.0 com licença em `web/static/xterm.LICENSE`. O CSS de utilitários foi gerado com Tailwind 3.4.17. Após acrescentar classes, regenere com o CLI e reinstale o serviço.

```bash
tailwindcss -i web/tailwind.css --content './web/static/{index.html,app.js}' -o web/static/tw.css --minify
make web-install
```

Testes sem alterar o cluster

```bash
cd web
go test ./...
python3 -B -m unittest
```
