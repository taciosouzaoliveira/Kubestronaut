# Como escalar o lab

O lab foi dimensionado para um host com 8 GiB de RAM. Com mais memória, ajuste as variáveis do Terraform (`terraform/variables.tf` ou um arquivo `*.tfvars` local).

## Sugestão para host com 16 GiB

| VM     | vCPU | RAM     | Observação                          |
|--------|------|---------|-------------------------------------|
| ks-cp  | 2    | 3072 MB | folga para audit log e encryption   |
| ks-w1  | 2    | 2048 MB | Falco + ingress juntos              |
| ks-w2  | 2    | 2048 MB | pode ficar ligado o tempo todo      |

## Passos

1. Ajuste as variáveis de RAM e vCPU.
2. Mude o número padrão de workers ligados de 1 para 2.
3. Recrie o lab: `make destroy && make up PROFILE=cka`.
4. Confira o consumo com `make status`.

## Próximo nível

A arquitetura pode ser levada para várias máquinas físicas, com um node por host, conectados pela mesma rede. Esse é o objetivo da última fase do roadmap.
