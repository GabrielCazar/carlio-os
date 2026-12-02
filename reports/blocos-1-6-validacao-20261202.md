# CarlIO OS — validação dos blocos 1 a 6 (2026-12-02)

A rodada usou a árvore de trabalho local. O repositório já continha mudanças
em andamento. Os resultados abaixo se referem à ISO reconstruída a partir
dessa árvore, inclusive suas alterações ainda não registradas no Git.

| Bloco | Evidência desta rodada | Gate aberto |
| --- | --- | --- |
| 1. Inicialização | Boots BIOS/UEFI em TCG local e NAS/KVM. Inventário e framebuffer passaram na suíte de hardware virtual. Panic e double fault produziram captura serial. | Watchdog e exceção `#UD` ficaram sem confirmação na rodada. Hardware físico não foi exercitado. |
| 2. Memória e processos | Host, boot CPL3, sessões e SIGALRM com EINTR em BIOS/UEFI local. SIGALRM também passou em BIOS/UEFI no NAS. | Stress dedicado com 5/32 GiB e hibernação sem aceite nesta revisão. |
| 3. Bloco e VFS | Suíte AHCI local passou escrita/leitura, ausência de disco e remoção. NAS/KVM registrou limite de 2 TiB, persistência VFS com remontagem e remoção em disco virtual. | Hardware físico e aceite dos backends nativos permanecem abertos. |
| 4. Contas e rede | Login, isolamento POSIX, UDP e comando DNS passaram em BIOS local. No NAS, os dois firmwares passaram supervisão TCP em CPL3 com parada e reabertura. | Prova local de conta em UEFI falhou no login. OpenSSH abriu 2222, mas não completou o banner. Samba não confirmou o listener. Faltam `getaddrinfo` em Arch/Ubuntu, SSH/SFTP e SMB autenticados e rede física. |
| 5. ABI Linux | Ubuntu `uname` passou em BIOS local. A sequência Arch chegou a `uname` e `cat` em ambos os firmwares, sem o marcador final. | Ubuntu em UEFI e transações ALPM/APT no alvo sem aceite nesta rodada. Continuam pendentes rollback, isolamento da instalação e cobertura de systemd. |
| 6. Interface | Console serial e framebuffer exercitados no boot local e no NAS/KVM. | Login gráfico, sessão recuperável, integração de aplicações e testes de autenticação gráfica pendentes. |

`cargo fmt --check`, `cargo test --all-targets` e Clippy estrito passaram
localmente após formatação e ajuste de iteração em um teste da ABI já em
andamento. O NAS executou também os testes de host. O teste host marcou um
caso como ignorado e registrou 292 testes na biblioteca principal.

## Evidências

- [Host local](logs/blocos1a6-atual-host-20261202-120555.txt), [Clippy](logs/blocos1a6-clippy.log), [BIOS local](logs/blocos1a6-atual-qemu-bios-20261202-120555.log), [UEFI local](logs/blocos1a6-atual-qemu-uefi-20261202-120555.log) e [NAS/KVM](logs/blocos1a6-atual-nas-20261202-121243.txt).
- [AHCI local](logs/blocos1a6-hardware-runner.log), [NAS 2 TiB e persistência](logs/blocos1a6-storage-nas-20261202-121406-filesystem-qemu-kvm.log) e [remoção no NAS](logs/blocos1a6-storage-nas-20261202-121406-ahci-remocao-qemu-kvm.log).
- [SIGALRM no NAS](logs/blocos1a6-abi-nas-20261202-121417.txt), [sessão em BIOS](logs/blocos1a6-session-bios.log) e [sessão em UEFI](logs/blocos1a6-session-uefi.log).
- [Serviços no NAS em BIOS](logs/blocos1a6-services-nas-20261202-121702-qemu-kvm-bios.log) e [em UEFI](logs/blocos1a6-services-nas-20261202-121702-qemu-kvm-uefi.log), [conta em BIOS](logs/blocos1a6-account-bios-runner.log), [conta em UEFI](logs/blocos1a6-account-uefi-runner.log), [OpenSSH](logs/blocos1a6-openssh-bios.log) e [Samba](logs/blocos1a6-smb-bios.log).
- [Arch BIOS](logs/blocos1a6-arch-bios.log), [Arch UEFI](logs/blocos1a6-arch-uefi.log), [Ubuntu BIOS](logs/blocos1a6-ubuntu-bios.log) e [Ubuntu UEFI](logs/blocos1a6-ubuntu-uefi.log).
