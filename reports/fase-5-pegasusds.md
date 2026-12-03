# Relatório — Fase 5: ABI para pegasusDS

## Contrato inicial — 2026-11-18

Congelado documentalmente o contrato `KERNEL_ABI.md` v1.0.0 com a tabela de
semânticas e estados reais das chamadas pedidas. Foram especificados os
protocolos propostos para dircache e auditoria, mais o threat model de servidor
de diretório. Criado `libcarlio` como membro local do workspace, com
`#![forbid(unsafe_code)]`, API Rust tipada e buffers emprestados via trait
`KernelAbi`.

Isso não implementa o transporte de syscalls em `libcarlio`, não conecta a
crate ao kernel ou ao pegasusDS e não instala canais ou controles de segurança.
O projeto Pegasus DS está em `~/Work/pegasus_ds`, mas o serviço `pegasusd` é
somente um scaffold que imprime uma mensagem e não exercita chamadas de sistema;
logo ainda não há workload de conformidade executável. A ABI Linux geral,
compatibilidade glibc/musl, capabilities
reais, `carlio_sandbox`, hooks LSM, keyring e integração de rede permanecem
pendentes. O gate CPL3 atual também falha no retorno de interrupção dos APs;
logo não se deve expor serviço de rede.

### Evidências

- `cargo fmt --all --check` — passou; [log](logs/pegasusds-abi-fmt-20261118.txt).
- `cargo test --workspace --all-targets` — passou: 159 testes do kernel, 1 de
  `carlio-logs`, 4 de `herm-fs`; a crate não tem testes de comportamento ainda;
  [log](logs/pegasusds-abi-host-20261118.txt).
- `cargo clippy --workspace --all-targets -- -D warnings` — passou;
  [log](logs/pegasusds-abi-clippy-20261118.txt).
- O serviço Pegasus ainda não contém workload (ver
  [`pegasusd`](../../pegasus_ds/services/pegasusd/src/main.rs)); nenhum teste
  QEMU do novo contrato foi executado. Os protocolos/canais também ainda não
  existem no kernel.
- Conectividade NAS/KVM: `ssh -o BatchMode=yes -o ConnectTimeout=8 nas-wifi
  'uname -a'` respondeu Linux x86_64.
- BIOS/UEFI QEMU para a correção de isolamento seguem reprovados nos logs da
  [Fase 2](fase-2-memoria-execucao.md); NAS conectado não substitui a correção
  nem autoriza alegar isolamento completo.

**Estado:** fase aberta. Nenhum critério de aceite funcional do pegasusDS está
fechado. Não houve publicação em registry interno nem alteração de boot.

### Correção — estado do dircache para Pegasus DS — 2026-11-27

O inventário de 18/11 precede a execução do daemon em CPL3. A prova de
desenvolvimento validou o socket local, a recusa de operações fora do
perfil e a liberação do endpoint na parada. A documentação da integração,
do protocolo e do roadmap agora aponta para as evidências por ambiente.

O comando `cargo test --offline --locked --workspace --all-targets --features dircache`
passou no host. BIOS e UEFI locais têm logs da prova de desenvolvimento
anterior. A prova anterior em NAS/KVM continua registrada no relatório de
validação. Hardware físico e reprodução com revisões publicadas seguem
pendentes.
[Host](logs/dircache-revalidacao-20261127-host.txt) ·
[BIOS](logs/pegasusd-perfil-desenvolvimento-bios.log) ·
[UEFI](logs/pegasusd-perfil-desenvolvimento-uefi.log) ·
[Relatório da integração](validacao-dircache.md)

## Próximos incrementos

1. Corrigir e provar CR3/CPL3/RSP0 e preempção em BSP/APs, BIOS/UEFI e NAS/KVM.
2. Integrar o transporte `KernelAbi` à ABI syscall Linux e criar testes de
   conformidade positivos, negativos e de falha.
3. Implementar capacidades e enforcement `carlio_sandbox`/`carlio_lsm`, com
   auditoria `EPERM` sem matar o processo.
4. Fechar VFS persistente, threads/futex/sinais, ELF dinâmico, TCP/AF_UNIX/IPv6
   e epoll necessários ao workload.
5. Adicionar/publicar o workload pegasusDS, habilitar os canais somente via
   capability + configuração de instalação e executar QEMU BIOS/UEFI e NAS/KVM.

### Operações de arquivo para SQLite em CPL3

Este registro documenta resultados de uma árvore de trabalho. O commit
de evidências inclui o relatório e os logs. As alterações de código
continuam na árvore local e precisam de revisão e validação em uma
revisão reproduzível.

A ISO desta prova foi construída da árvore de trabalho do CarlIO OS
sobre `f424029a73c6a6db95db367e9f0e227fd0a0e483`, com alterações locais,
e tem SHA-256
`47cb28f5359a9df244b2239520f9e78db7feb99916ee57be0ff50543d28c25f9`.
A revisão de referência do daemon é
`594f0ae1a226b6a7ac8c3e891ba71052a9cfd5b6`.

- [BIOS local](logs/pegasus-sqlite-abi-bios.log) e
  [UEFI local](logs/pegasus-sqlite-abi-uefi.log) confirmam em CPL3 a
  escrita posicional, truncamento e lock, com saída zero.
- [BIOS no NAS/KVM](logs/pegasus-sqlite-abi-nas-20261203-000431-qemu-kvm-bios.log)
  e [UEFI no NAS/KVM](logs/pegasus-sqlite-abi-nas-20261203-000431-qemu-kvm-uefi.log)
  passaram com a mesma ISO. [Resumo do NAS](logs/pegasus-sqlite-abi-nas-20261203-000431.txt)
- A suíte de biblioteca passou com 301 testes no host, incluindo
  concorrência entre proprietários do mesmo inode e liberação do
  lock ao fechar um descritor duplicado.
- A revisão integrada do kernel e do daemon ainda precisa de um par
  reproduzível de artefatos. A prova do daemon em CPL3 permanece aberta
  para autenticação, recusa, commit, reabertura após reinício e rollback
  após falha. Os bloqueios são o transporte Unix de fluxo com
  credenciais verificadas e o volume persistente para SQLite. O daemon
  também exige SELinux enforcing e confere a montagem LUKS2 por
  `/proc/self/mountinfo` e pelo UUID do device mapper no sysfs.

### Bootstrap do daemon atual em CPL3

`CARLIO_TEST_PEGASUS_ROOT` compila o commit
`594f0ae1a226b6a7ac8c3e891ba71052a9cfd5b6` a partir de `git archive`.
O ELF observado tem SHA-256
`df1a0aef055019e3ddf687228f6b707f5b81ad1fdfe30e31e698f39bfd51e76e`.
A prova usou a ISO identificada na seção anterior e um disco ext4
descartável. O launcher executa `pegasusd bootstrap` em CPL3. O resultado
exigido é a mensagem de recusa por falta de volume LUKS2 ou SELinux
enforcing, seguida de saída 1.

- [BIOS local](logs/pegasusd-bootstrap-cpl3-bios.log) e
  [UEFI local](logs/pegasusd-bootstrap-cpl3-uefi.log).
- NAS pendente. O servidor recusou a escrita dos artefatos descartáveis
  antes do QEMU. [Registro da tentativa](logs/pegasusd-bootstrap-cpl3-nas.txt)

Para repetir a prova:

```sh
CARLIO_TEST_PEGASUS_ROOT=../pegasus_ds ./scripts/test-disk-exec-qemu.sh \
  build/carlio-os-disk-exec-test.iso reports/logs/pegasusd-bootstrap-cpl3-bios.log
```

O daemon encerra antes de abrir o SQLite. O gate transacional permanece
aberto. Para executar `serve` são necessários um volume protegido com
semântica persistente para o banco e seu journal, um listener
`AF_UNIX/SOCK_STREAM` com `SO_PEERCRED` e timeouts de socket. A recusa de
bootstrap cobre a política de volume. A recusa de clientes será medida
depois que o listener aceitar conexões autenticadas.
