# Roadmap do CarlioOS

## Propósito do produto

Entregar um sistema operacional estável e seguro para servidores/NAS x86_64,
com kernel CarlioOS implementado em Rust e userland compatível com Arch Linux e
Ubuntu (Debian packaging). A
meta inclui compatibilidade progressiva com pacotes Debian (`.deb`), RPM
(`.rpm`), executáveis Windows (`.exe`), AppImage, Flatpak/Flathub e Snap. A
console nativo será o zsh da userland Arch ou um shell escrito em Rust com
compatibilidade de comandos e plugins zsh validada por matriz. A arquitetura de
64 bits (CPU x86-64, kernel, endereços virtuais, processos, ELF e ABI) é um
requisito de ponta a ponta; nenhuma camada pode truncar endereços ou tamanhos
para 32 bits. O sistema deve
inicializar em BIOS e UEFI, oferecer armazenamento recuperável, rede e serviços
de servidor, suportar contas e permissões reais, e proteger discos e dados já
existentes durante instalação e atualização. Pacman/ALPM e aplicações Arch são
prioridade; compatibilidade com formatos de pacotes não significa execução
automática. Plasma/SDDM, execução nativa de aplicações Windows, Windows em VM e agentes de IA são metas posteriores,
dependentes das mesmas fundações de processos, rede e segurança.

O primeiro uso será em mídia descartável e QEMU. A ISO só será considerada beta
instalável após passar os critérios de saída e validação no hardware equivalente
ao NAS. Até lá, o sistema é experimental e não deve receber dados reais.

## Princípios e limites

- Kernel e componentes próprios em Rust; alvo x86_64 de 64 bits, boot Limine
  BIOS/UEFI e mensagens próprias em pt_BR.
- Preservar endereços e tamanhos de 64 bits em memória física/virtual, ELF64,
  syscalls, I/O e armazenamento. O allocator cobre até 32 GiB e o boot QEMU já
  valida frames acima de 4 GiB; essa capacidade continua passando por validação
  de regressão junto com os demais gates do kernel.
- Manter o kernel CarlioOS implementado em Rust. Arch Linux é a base de userland desejada, não um
  kernel a ser substituído. Isso exige uma ABI Linux progressivamente
  compatível; não é algo que pacman sozinho resolva.
- Priorizar o papel de servidor/NAS headless, armazenamento e recuperação antes
  de desktop e integrações opcionais.
- Uma função só é “suportada” após testes positivos, negativos e de falha no
  QEMU. Testes em NAS são feitos quando a conexão `nas-wifi` está disponível;
  falha de rota/conexão deixa a validação remota pendente, sem bloquear o
  trabalho local nem ser reportada como sucesso.
- Usar somente imagens e discos descartáveis nos testes de escrita. Não testar
  instalador contra discos de origem ou unidades com dados do NAS.
- Reservar 16 GiB do disco de sistema para logs persistentes e paginação,
  contabilizados como uma área dedicada e configurável no instalador. Perfil
  inicial de projeto: 1 GiB para logs e até 15 GiB para swap; swap só pode ser
  ativado após VM estável e bloco confiável. Não consumir dados de volumes NAS.
- Registrar comando, resultado e log serial em `reports/logs/`, e atualizar o
  relatório da etapa. Nunca guardar segredos em código, logs ou argumentos.

A [revisão de engenharia de 26/11](../reports/revisao-engenharia-20261126.md)
registra a ordem de correção e os critérios de segurança ainda abertos para o beta.

## Estado dos subsistemas do kernel

O critério de conclusão é o comportamento integrado no kernel, com casos
positivos, negativos e de falha; modelos host e detecção PCI não bastam.

| Subsistema | Implementado e validado | Gate que continua aberto |
| --- | --- | --- |
| Processos / scheduler | Filas por CPU, roubo, TSS/stacks RSP0/IST e timer LAPIC por CPU; `ProcessResourceBundle` associa Process, VM, CR3 e stack via token; fault CPL3 registra vetor, código e endereço. Registros históricos: boot 4 CPUs, 25 ACKs TLB e sobreposição CPL3 em dois APs | QEMU local BIOS/UEFI com quatro CPUs confirmou a preempção, a quiescência e 512 ciclos mmap/munmap em cada AP de teste. Ownership direto da VM, stress sustentado e revalidação NAS permanecem abertos ([relatório](../reports/implementation-local-pendente-validacao.md#revalidação-local--2026-11-23)) |
| Módulos do kernel (LKMs) | Parser ET_REL host com relocations x86_64, extração de exports da `.symtab`, registro persistente host, lookup kernel/módulos e contabilidade host de dependências; `SmpPageTableManager::protect` com shootdown testado em host ([log fase 2](../reports/fase-2-memoria-execucao.md)) | Ciclo runtime ainda não ligado; backend x86_64 para alocação/mapeamento/invocação, bloqueio de novas chamadas, rollback transacional e quiescência SMP; gates QEMU/NAS que carreguem objetos ET_REL positivos, negativos e de falha |
| Memória | Bitmap até 32 GiB, VM x86-64, folhas user owned, heap expansível e shootdown xAPIC com ACK | Contabilidade confirmada na fixture CPL3. Allocator geral e stress SMP sustentado pendentes; swap experimental com adesão explícita em imagens novas |
| Drivers / E/S | PCI read-only, framebuffer Limine, adaptador BlockDevice AHCI e Ethernet Intel QEMU; prioridade de filesystem em ext4/FAT32 | Validação física de AHCI e demais dispositivos (RTL8111/I219, EHCI/xHCI, iGPU), timeout/remoção em hardware |
| VFS | Rootfs ext4 prioritário/FAT32 alternativo detectado em MBR/GPT e montado no boot; leitura, stat/access, ELF loader por mount, `execve` transacional limitado e copy-up/escrita em overlay persistente em mídia dedicada; Hermione arquivado | Escrita nativa ext4/FAT32, whiteouts/rename/unlink, limites atuais de 16 KiB e 40 nós, nomes longos FAT, recursos ext4 completos, validação QEMU/NAS do execve e enforcement integral de inode/processo |
| Rede | Intel 82574L emulada, TCP IPv4 ativo/passivo e espera integrada ao escalonador em VM | Drivers físicos, DNS para aplicações, SSH/SFTP e SMB ainda sem aceite |
| Syscalls (SCI) | Entrada x86-64 `SYSCALL`; CPL3 valida identidade/grupos, `getpid`/`gettid`, `clock_gettime`/`clock_getres` monotônicos, `brk` positivo, `mmap/munmap`, `execve` transacional limitado, VFS e serial; `mprotect` parcial foi conectado, validação suspensa | NAS UEFI smoke aberto: a prova de duas CR3 não observou preempção de timer e o probe de page tables falhou ([relatório](../reports/fase-4-aplicacoes-linux.md), [log](../reports/logs/fase4-linux-abi-timers-nas-20261119-021821-qemu-kvm-uefi.log)). Ainda faltam gates de `execve`, `CLOCK_REALTIME`, dependências ELF completas, relocations/glibc, GNU version tables, TLS, sinais, futex, chamadas completas de threads, mapeamento de arquivo, mounts no VFS e compatibilidade geral glibc/systemd |
| Pegasus DS / servidor de diretório | Operações do diretório em memória pelo executável dinâmico em CPL3 sobre ext4, com status zero em BIOS e UEFI no QEMU local e no NAS/KVM. Contrato ABI v1 e interface Rust `libcarlio` documentados. [Integração](PEGASUS-DS.md) | Serviço de diretório funcional, transporte de `libcarlio`, capabilities, sandbox, LSM, keyring, AF_UNIX/SCM_RIGHTS, IPv6/TCP/epoll, canais opt-in, verified boot e validação do serviço no NAS |
| Interrupções | IDT/exceções, PIT/watchdog, timer LAPIC e IPI de TLB com ACK | IRQs de teclado, USB, rede e disco ligados a drivers; tratamento/recovery físico |

A prioridade física é NAS-first para AHCI `8086:1c02`, RTL8111 `10ec:8168`,
EHCI `8086:1c2d/1c26` e vídeo `8086:0152`; depois estação para AHCI
`8086:282a`, I219-LM `8086:15d7`, xHCI `8086:9d2f` e iGPU `8086:1916`.
Veja a [matriz de hardware e prioridade](HARDWARE-BASE.md). Até validação
direta nos dispositivos, estes alvos continuam pendentes.

## Sequência reestruturada

As etapas são gates técnicos: uma etapa pode ser trabalhada em paralelo apenas
quando não depende de recursos ainda ausentes, mas não pode ser marcada como
validada antes de cumprir seus critérios.

### 0 — Contrato de 64 bits, beta e matriz de hardware

Fechar a configuração de produto: CPU x86-64 e execução integral em 64 bits,
BIOS/UEFI, modo headless, discos e
controladores necessários, estratégia de instalação sem apagar dados, política
de atualização/recuperação e conjunto mínimo de serviços do NAS. Manter uma
matriz que separe “detectado”, “driver implementado” e “validado”. Alvos de
referência estão em `docs/HARDWARE-BASE.md`.

**Aceite:** matriz de dispositivos e cenários QEMU definida; critérios de
preservação de discos aprovados; contratos que rejeitam overflow/truncamento em
endereços e tamanhos; boot apenas em long mode; scripts locais reproduzíveis e
logs associados. Este gate é documental e acompanha todas as etapas.

### 1 — Inicialização e hardware mínimo

Estabilizar Limine, memória entregue pelo bootloader, HHDM, exceções, timer,
serial e diagnóstico de falhas. Entregar enumeração PCI somente leitura e uma
prova experimental de bloco AHCI em QEMU. Esta fase não promete drivers do NAS:
AHCI físico, rede Realtek (`10ec:8168`), USB EHCI e vídeo Intel (`8086:0152`)
continuam como trabalho posterior, guiado pela matriz de hardware. A pilha
TCP/IP, DNS, sockets e TLS depende de driver de rede e é posterior.

**Aceite:** boots BIOS/UEFI em QEMU; mapa/HHDM e diagnóstico serial; cenários
positivos e negativos com mídia QEMU descartável; loops de polling limitados e
falhas reportadas sem espera infinita; logs locais reproduzíveis. A validação
no NAS/KVM complementa o gate quando conectável. Timeout/remoção durante I/O e
suporte a controladores físicos ficam registrados como riscos, sem alegação de
suporte físico.

**Estado (2026-11-16): concluída para o escopo QEMU local e NAS/KVM; hardware físico pendente.**
O fechamento final passou `cargo fmt --check`, Clippy com `-D warnings` e 159
testes host localmente e no NAS/KVM; boots BIOS/UEFI passaram em QEMU TCG local
e KVM no NAS. O build de diagnóstico AHCI passou IDENTIFY, escrita/leitura,
erro ATA inválido e ciclo Hermione (formatação descartável, remontagem e scrub)
em disco raw de 16 MiB local e no NAS/KVM. A escrita remota ficou confinada a
`/tmp/carlioos-*`. Não foi induzido timeout real nem remoção física durante
I/O; controladores físicos não foram testados.
Evidências: [relatório da Fase 1](../reports/fase-1-inicializacao.md),
[host/Clippy local](../reports/logs/fase1-fechamento-final-host-20261116-190018.txt),
[QEMU BIOS/UEFI local](../reports/logs/fase1-fechamento-final-qemu-bios-20261116-190018.log),
[NAS/KVM host](../reports/logs/fase1-final2-nas-20261116-185928.txt) e
[AHCI NAS/KVM](../reports/logs/fase1-final2-nas-20261116-185928-filesystem-qemu-kvm.log).

Vídeo: framebuffer RGB de firmware/bootloader consumido pelo kernel, IDs das
iGPUs Intel alvo reconhecidos e pixels escritos por CPU. QEMU BIOS/UEFI local e
NAS/KVM passou. Ainda não há modesetting Intel, aceleração, detecção de
conectores nem controle HDMI/DP. Ver [relatório de vídeo](../reports/fase-video.md).

### 2 — Memória e execução isolada do kernel

O kernel já pode copiar as páginas residentes de um espaço de usuário
para frames privados, preservando as permissões, as VMAs e o valor de
`brk`. O teste de boot compara páginas reais de código e pilha e verifica
a liberação da cópia. Páginas em swap devem voltar à RAM antes da cópia.
Na ABI x86-64, `fork` cria um filho independente para processos de thread
única fixados a uma CPU. O filho herda as credenciais,
registradores, TLS, estado x87/SSE, descritores seriais, pipes e arquivos
abertos e sockets IPv4. Pai e filho compartilham a posição dos arquivos
herdados e o estado das conexões e listeners. `getppid`
informa o PID do pai vivo. `wait4` permite esperar um PID filho ou qualquer
filho, com bloqueio ou `WNOHANG`. Ainda faltam grupos de processos,
`rusage`, entrega de SIGCHLD, limpeza automática de órfãos e herança dos
sockets locais do broker de diretório.
[BIOS](../reports/logs/bloco-2-vm-copy-nas-20261126-110327-qemu-kvm-bios.log) · [UEFI](../reports/logs/bloco-2-vm-copy-nas-20261126-110327-qemu-kvm-uefi.log)

**Estado (2026-11-24): critérios locais aprovados; fechamento pendente de
NAS/KVM.** BIOS e UEFI com quatro CPUs passaram com 5 GiB e 32 GiB,
incluindo acesso e liberação de frames acima de 4 GiB. A prova com a ISO
instrumentada passou em BIOS e UEFI com dois APs, 8.192 ciclos por AP,
heap global expansível, faults isolados, reaper com três ACKs e execve
de ELF estático em ext4. Os três acessos SSH ao NAS ficaram indisponíveis.
[Matriz e evidências atuais](../reports/fase-2-memoria-execucao.md).

Atualização (2026-11-15): a revisão conjunta mais recente passou 106 testes host
localmente e no NAS. O
allocator bitmap agora cobre até 32 GiB; QEMU TCG local BIOS/UEFI com 32 GiB e
QEMU/KVM NAS BIOS/UEFI com 5 GiB alocaram, escreveram, leram e liberaram um
frame acima de 4 GiB. O host NAS tem 8 GiB e não conseguiu reservar 32 GiB para
KVM. QEMU BIOS/UEFI local e NAS/KVM com 4 CPUs comprovam TSS/stack de entrada
por CPU, timer LAPIC, 18 shootdowns remotos e a prova CPL3/reaper no BSP. O
scheduler tem 64 CPUs e 64 slots com filas locais/roubo, mas a carga CPL3
concorrente nos APs e estruturas dinâmicas ainda não foram comprovadas. O probe
agora carrega ELF ET_EXEC através do VFS de boot e monta `argc`/`argv`/`envp`;
esse VFS permanece inline/de teste e não oferece `execve` geral.

Revalidação (2026-11-16): `cargo fmt --check`, Clippy com `-D warnings`, 160
testes host, QEMU TCG BIOS/UEFI com 32 GiB e NAS/KVM BIOS/UEFI com 5 GiB
passaram; os boots verificaram frames acima de 4 GiB e 20 shootdowns com ACK.
`mmap/munmap` CPL3 passou integrado à VMA/ownership/page tables, e o teste
negativo ELF rejeita overflow `u64 → u32`. A fase segue aberta: falta stress
CPL3 concorrente nos APs, ownership completo do bundle de processo e stress
concorrente real de VM/allocator; `brk` não tem probe CPL3 dedicado. Evidências e limites no
[relatório da fase 2](../reports/fase-2-memoria-execucao.md).

Meta de escala para servidor: capacidade de processos configurada pela memória
disponível, filas por CPU, backpressure, contabilização de memória por serviço,
e medições sob carga. Gate inicial de projeto: o teste host já percorre 10 mil
processos leves executáveis em round-robin; faltam contenção e medidas de
memória/latência em hardware e QEMU. Medir esses custos antes de escolher limites. Serviços
de arquivos exigem cache e I/O concorrente com recuperação; hospedagem de VMs
exige backend VT-x/AMD-V e isolamento de dispositivos. Nenhum desses serviços
de servidor está entregue hoje. Consulte o [relatório da fase
2](../reports/fase-2-memoria-execucao.md).

Revalidação do bundle (2026-11-19): host e QEMU BIOS/UEFI local passaram; NAS/KVM
BIOS passou com 5 GiB. NAS UEFI repetiu falha na prova de preempção e no probe
de page tables. O `Process` agora guarda manifesto que encaminha syscall e
reaper ao registro de VM, ainda fixo no backend. Stress sustentado e ownership
direto dos objetos continuam abertos; evidências no relatório da
[Fase 2](../reports/fase-2-memoria-execucao.md).

Aceite virtual da fase 2 (2026-12-02). O teste dedicado confirmou preempção
CPL3 na mesma CPU entre dois espaços de endereçamento. O stress passou com
quatro vCPUs em QEMU local e NAS/KVM, incluindo isolamento de faltas, ACKs de
TLB e recuperação de frames. A validação física permanece aberta.
[Relatório da fase](../reports/fase-2-memoria-execucao.md).

**Meta de capacidade do kernel:** suportar até 32 GiB de RAM física instalada,
incluindo alocação e mapeamento de frames acima de 4 GiB. O bitmap e os contadores
devem cobrir esse limite sem truncamento; memória acima do limite configurado
deve ser explicitamente ignorada e contabilizada. Aceite inclui boot QEMU com
mais de 4 GiB, alocação/liberação de frames acima da fronteira de 4 GiB e teste
com 32 GiB, além do fallback com menos memória.

O mapa Limine alimenta o allocator de frames; paginação de quatro níveis,
AddressSpace/CR3 independente, ownership das folhas user, heap first-fit global
com expansão por frames, faults CPL3 isolados na prova, filas locais com roubo,
timer LAPIC local e reaper com cleanup genérico fora do lock já existem. A prova
de boot agora cria processos a partir de ELF64 ET_EXEC instalado no VFS,
verifica leitura/execução e monta stack inicial `argc`/`argv`/`envp` no espaço
registrado no scheduler. O VFS ainda é fixo e usa imagens inline de teste; isso
ainda não implementa `execve` geral nem storage persistente. Permanecem
pendentes: stress CPL3 simultâneo nos APs, tabela de processos/pilhas
dinamicamente dimensionadas, ownership integral do bundle de recursos e
expansão do heap de usuário. Tentativas de stress CPL3 nos APs mostraram falha
no retorno ao idle/reaper, então não são consideradas aprovadas. Locks IRQ-safe
protegem scheduler, pool e heap; isso ainda não comprova carga SMP geral de
VM/allocator. O swap continua condicionado à fase de bloco e não é requisito
para habilitar o restante da fase 2.

Incremento SMP de VM (2026-11-15): `SmpPageTableManager` serializa map/unmap
com lock IRQ-safe e exige um `TlbShootdown` explícito cujo contrato aguarda
invalidação remota. O backend xAPIC instala vetor IPI 0xF1, invalida traduções
locais e transmite a todos os APs online. Cada AP recarrega CR3 (e alterna PGE
quando necessário), envia EOI e publica ACK; timeout para o kernel de forma
fail-closed. O caminho arquitetural de `PageTableAccess` agora usa esse backend
no boot. A prova QEMU de quatro CPUs completou 18 shootdowns remotos durante a
prova de VM/runtime. Um teste host faz quatro workers executar 128 ciclos de
map/lookup/unmap e verifica 1024 pedidos pelo contrato. A implementação atual
tem filas por CPU, roubo, TSS/stacks RSP0/IST e timer LAPIC por CPU; a prova
histórica registrou boot com 4 CPUs, 25 ACKs de TLB e CPL3 sobreposto em dois
APs. A revalidação atual do probe CPL3 falha, e stress de scheduler/VM/allocator
segue pendente. Objetos VM ficam no backend e a tabela/pilhas têm capacidade
fixa.

O boot reconhece uma imagem dedicada e conecta o coletor de erros ao anel
persistente. Quando a reserva habilita o swap experimental e há credenciais de
sessão via RDRAND, o kernel aceita `MADV_PAGEOUT` para uma página anônima por
espaço de endereçamento e restaura a página em um page fault CPL3. O limite
global é de 64 páginas de 4 KiB. Evicção automática sob pressão de memória,
validação sustentada em SMP, timeout/remoção durante I/O e aceite em hardware
seguem pendentes.

`src/sync.rs` agora tem `IrqSpinLock<T>`, que salva/desativa IRQs locais e
restaura o estado após liberar o lock; scheduler, pool de pilhas e heap usam
essa primitiva. Testes host verificam exclusão mútua, mas não validam a
instrução `cli/sti` sob IRQ real. O boot inicia APs e executa uma tarefa
limitada de prova em cada AP. O scheduler tem filas por CPU e roubo, TSS/stacks
RSP0/IST e timer LAPIC por CPU; resultados históricos confirmaram execução
CPL3 sobreposta em dois APs. O reaper e o backend xAPIC têm prova pontual de
ACKs, mas o stress SMP sustentado de scheduler/VM/allocator continua aberto.

**Aceite para fechar a fase:** alocação/liberação sem sobreposição em toda RAM
até 32 GiB; mapeamentos protegidos; execução ELF originada do VFS; processos
isolados; faults confinados e recursos recolhidos; scheduler e sincronização
SMP validados sob concorrência; syscalls inválidas rejeitadas. **Progresso:**
bitmap estático consome regiões `usable` do Limine até 32 GiB e a prova de boot
acessa frame acima de 4 GiB. `PageTableManager` de quatro níveis edita o
CR3 do Limine, valida map/unmap, invalida o TLB local e aguarda ACK remoto xAPIC
dos APs antes de retornar, além de liberar tabelas vazias; prova BIOS/UEFI
passou em QEMU local e NAS/KVM. A GDT contém seletores ring 3
e a TSS recebe RSP0/IST; a prova controlada CPL3 valida retorno e faults.
`map_user` valida
folhas no half inferior com bit U/S e `AddressSpace` cria PML4 próprio,
compartilha o half superior e mapeia/desmapeia VAs user. O smoke QEMU troca
temporariamente para esse CR3 em CPL0, verifica a VA ausente no CR3 kernel e
retorna com teardown. `OwnedAddressSpace` agora associa frames de folhas aos
processos e recupera frames/tabelas no encerramento explícito, validado em
QEMU BIOS/UEFI local e NAS/KVM. A prova de preempção por timer entre dois CR3s
está integrada ao probe de boot. Faults de processos gerais, scheduler SMP de
produção e loader do VFS seguem pendentes.
`src/heap.rs` contém um
allocator first-fit de região com alinhamento, divisão, coalescência e rejeição
de liberações inválidas; `deallocate` valida a cadeia desde a arena e o payload
exato, sem confiar em metadados adjacentes ao ponteiro recebido. O heap global
protegido usa arena estática de 64 KiB; expansão por páginas segue pendente.
`IrqSpinLock` agora é usado por scheduler, pool de pilhas e heap. SMP detecta
APs, executa uma tarefa limitada em cada AP e atende shootdown xAPIC com ACK;
ainda faltam scheduler nos APs, filas/contextos por CPU e threads persistentes.

Estado atual (2026-11-15): a prova BIOS/UEFI local e NAS executa duas imagens
ELF fixture em espaços owned distintos, com PT_LOAD, permissões RX/NX, stack,
CR3/RSP0, preempção por timer, #PF isolado, SYS_EXIT e reaper. O heap global de
bootstrap usa IrqSpinLock sobre arena estática de 64 KiB. O scheduler mede a ocupação e um
teste exercita 10 mil ciclos de criação/saída/reuso; capacidade continua fixa
por parâmetros const e não valida 10 mil processos simultâneos. Faltam fonte
ELF no VFS, ABI de argumentos/ambiente, allocator expansível seguro fora de
IRQ, scheduler de produção em APs e recursos de processo com ownership
genérico. Evidências no [relatório da fase 2](../reports/fase-2-memoria-execucao.md).
Os leitores FAT32 e ext4 implementam `ReadOnlyMountBackend`. O boot agora
enumera partições MBR/GPT no AHCI, prioriza ext4 (FAT32 como fallback), tenta
montar a partição em `/` e conecta leituras/stat/access e o carregador ELF ao
backend. O copy-up do VFS limita cada arquivo a 16 KiB. O overlay é gravado
na mídia dedicada `CARLIO-PERSIST-02` quando provisionada.

### 3 — Bloco, filesystems e recuperação

**Aceite em VM concluído (24/11/2026).** NAS/KVM validou BIOS e UEFI,
leitura FAT32 por syscall, execução ext4, replay de metadados, overlay
persistente, timeout com COMRESET e retirada do disco SATA com o HBA
presente. A prova de 2 TiB atingiu o último setor. A retirada foi feita
com um comando pendente em `PxCI` antes do DMA, no QEMU de diagnóstico.
A validação elétrica e os backends nativos graváveis de uso geral
permanecem fora do aceite em VM. [Relatório e evidências](../reports/fase-3-bloco-filesystems.md).

**Prioridade de produto:** ext4 é o filesystem principal para rootfs e volumes
Linux; FAT32 é central para a partição EFI e mídia removível/intercâmbio. Ambos
começam com montagem somente leitura e são integrados ao VFS antes de habilitar
escrita. Hermione está arquivado: conservar código e evidências existentes,
sem ampliar formato, driver, rootfs ou critérios de aceite para esse filesystem.

**Meta de capacidade:** endereçar discos de até 2 TiB (2^32 setores de 512
bytes) sem truncar LBA, contagem de setores, offsets ou tamanhos em bytes.
Aceite inclui leitura/escrita verificadas no início, perto da fronteira de 2 TiB
e no último LBA em dispositivo/imagem esparsa descartável.

Definir `BlockDevice` uniforme, cache/flush, timeout, cancelamento e tratamento
de remoção/erro. Exercitar falhas e cortes de energia em QEMU. Priorizar a
montagem FAT32/ext4 em leitura, ligá-las ao namespace e às syscalls; adicionar
escrita apenas depois de validar metadados e recuperação. Hermione permanece
arquivado como formato experimental e não é dependência para rootfs, montagem ou
aceite desta fase. SQLite é posterior a filesystem e allocator.

Separar integridade de confidencialidade: CRC/checksum detecta erro acidental;
criptografia exige fonte de entropia, KDF, cifra autenticada, tratamento de
chaves e testes de bloqueio/limpeza. Redundância, scrub persistente e reparo
validado são gates separados. Montagem normal só depois de identificar com
segurança mídia do sistema versus dados.

**Aceite:** montagem somente leitura FAT32/ext4 contra imagens conhecidas e
acesso a arquivos pelo VFS/syscalls; escrita e remontagem após teste de falha;
timeout e remoção durante I/O sem corrupção silenciosa. Criptografia não será
chamada de protegida antes de testes de senha correta/incorreta, corrupção
autenticada e limpeza de chave.

**Histórico arquivado:** Hermione v3 em mídia descartável passou testes host e
QEMU, incluindo gravação espelhada, replay do journal após diretório rasgado,
checksum, reparo de uma cópia e rejeição de duas cópias corrompidas. Esse histórico
não é aceite corrente da fase nem valida montagem, cifra ou tolerância à falha.

**Estado implementado:** o contrato genérico de bloco fica em `src/block.rs`;
os leitores ext4/FAT32 e o adaptador AHCI usam esse contrato sem depender do
módulo Hermione. O VFS passa offsets de leitura aos backends; o kernel conecta a
descoberta MBR/GPT e o mount do rootfs no boot. Syscalls `open/read/write/stat`
usam o rootfs. As alterações usam o overlay do VFS, que persiste dados e
metadados em mídia dedicada com o layout `CARLIO-PERSIST-02`. O layout
anterior mantém o overlay em RAM. Em imagens descartáveis, o backend ext4
altera permissões no inode e atualiza seu CRC32C. O backend FAT32 altera o
atributo somente leitura na entrada de diretório. Ambos recuperam o setor
de metadados por redo externo após reboot. O suporte gravável geral aos
backends montados inclui trabalho futuro de alocação e atualização de
diretórios.

**Histórico de mounts (2026-11-16):** VFS delega leitura ao backend tipado de
mount. FAT32 lê caminhos com nomes curtos 8.3; ext4 lê arquivos regulares via
inodes, diretórios lineares e extents no modo somente leitura. Os testes host
passaram e a regressão de boot BIOS/UEFI passou local/NAS. O smoke boot não
monta imagens ext4/FAT32 dentro do kernel. Permanecem fora do escopo: nomes
longos FAT, recursos avançados/journal/checksums ext4, escrita, descoberta de
partições e ligação do driver AHCI ao VFS. Não é suporte completo nem liberação
para testes em discos com dados.

O driver AHCI passa a expor `AhciBlockDevice` para os consumidores do kernel,
com I/O serializado, checagem de LBA e IDENTIFY. O smoke Hermione usa esse mesmo
adaptador e passou em QEMU TCG e NAS/KVM com mídia raw descartável. Ainda não há
parser GPT/partições nem montagem automática; nenhum disco físico foi gravado ou
validado. Os controladores RTL8111, I219-LM, EHCI/xHCI e a integração ext4/FAT32
no boot seguem pendentes.

**Syscalls VFS (2026-11-16):** `open/openat`, `read`, `write`, `lseek` e
`close` agora usam arquivos do VFS inline e descritores limitados por processo;
`fd 0/1/2` continuam ligados à serial. O probe CPL3 abre
`/programas/probe`, lê um byte e fecha o descritor. Host (140 testes), boots
BIOS/UEFI local e NAS/KVM e o smoke AHCI com mídia QEMU descartável passaram.
Isso ainda não conecta descritores aos backends montados FAT32/ext4,
não implementa `O_CREAT` e não valida leitura positiva da serial em CPL3.

Hermione/`herm-fs` já tem contrato de bloco, backend AHCI experimental em QEMU,
volume persistente v3, journal redo de metadados, duas cópias de dados e scrub
com reparo quando existe uma cópia válida. O host injeta cortes em cada escrita
e `flush`; em 16/11/2026, QEMU local e NAS/KVM repetiram IDENTIFY, WRITE/READ,
erro ATA, formatar, remontar e scrub em imagens descartáveis. Isso não simula
corte de energia QEMU. Faltam o gate explícito de corte de energia durante
commit, timeout/remoção durante I/O, controladores físicos e montagem normal.
Logs: [QEMU local](../reports/logs/fase2-storage-qemu-local-20261116.log),
[NAS/KVM](../reports/logs/fase2-storage-20261116-nas-20261116-191947-filesystem-qemu-kvm.log).

Atualização de capacidade: o formato e `herm-fs` agora aceitam exatamente
`2^32` setores (2 TiB); teste com imagem esparsa grava/lê o último LBA e rejeita
um setor além. Isso fecha apenas a faixa endereçável no backend de imagem; não
prova AHCI físico nem interoperabilidade. Em 24/11/2026, o adaptador AHCI
também gravou, executou flush e releu padrões distintos no LBA 1 e nos
dois últimos LBAs de um QCOW2 esparso de 2 TiB no NAS/KVM. Leitura e escrita
no primeiro LBA fora da imagem retornaram `OutOfRange`.
[Log AHCI/KVM](../reports/logs/fase-3-capacidade-nas-20261124-131517-filesystem-qemu-kvm.log).

**Histórico de protótipo arquivado (2026-11-16):** `storage-test` local TCG e
NAS/KVM passou IDENTIFY, WRITE/READ, erro ATA, Hermione formatar/remontar/scrub
em raw temporário de 16 MiB. Ver logs [local](../reports/logs/fase2-final-storage-qemu-local-20261116.log),
[NAS/KVM](../reports/logs/fase2-final-20261116-nas-20261116-192713-filesystem-qemu-kvm.log)
e [build](../reports/logs/fase2-final-storage-build-20261116.log). Permanecem abertos
corte de energia QEMU, timeout/remoção durante I/O, montagem normal e
controladores físicos; portanto nenhum journal geral nem confiabilidade para
dados reais é afirmado.

**Provisionamento experimental em imagem RAW dedicada.** O comando abaixo cria
uma imagem esparsa de 16 GiB com coletor persistente, overlay VFS e 64 páginas
de swap experimental. `--size-mib` controla o tamanho da imagem e
`--swap-pages` aceita de 0 a 64, com padrão 0. Imagens legadas v1/v2 mantêm
o layout e a ativação anteriores, com o mesmo limite de 64 páginas.

```sh
python3 scripts/provision_storage.py carlio-reserva.raw --vfs --swap-pages 64
```

O provisionador cria exclusivamente um arquivo novo. A reserva interna no
disco de instalação e o perfil de produção de 1 GiB para logs e até 15 GiB
para swap continuam pendentes.

### 4 — VFS, contas, permissões e serviços de rede

Construir VFS e mounts sobre filesystems reais; manter organização modular
(`/programas`, `/configuracoes`, `/usuarios`, `/sistema`, `/dados`,
`/temporarios`), mas respeitar os caminhos esperados por programas Linux
(`/usr`, `/etc`, `/var`, `/home`, `/run`, `/dev`, `/proc`, `/sys`). A estrutura
modular é organização e política, não deve quebrar o padrão de caminhos Linux.
Ligar UID/GID, modos, ACL/capabilities conforme necessário, credenciais
protegidas e login a processos isolados. Para o NAS, priorizar rede, SSH/SFTP e
SMB; demais protocolos ficam atrás dos serviços essenciais.

**Aceite:** negação e concessão verificadas no kernel/VFS, isolamento entre
usuários/processos, persistência segura de contas, login real, rede funcional,
autenticação negativa e serviços headless reiniciáveis.

**Banco de contas no overlay:** ao abrir o overlay persistente, o kernel
verifica `/etc/carlio-accounts.db`. O arquivo deve pertencer a UID/GID 0
e ter modo `0600`. Os diretórios pais devem pertencer a UID 0 e proibir
escrita por grupo e outros. Em teste host, um snapshot restaurado conservou
essas permissões e forneceu as credenciais e grupos da sessão após
autenticação. Em QEMU BIOS e UEFI, o cenário `--accounts` de
`scripts/test-persistence-qemu.py` gravou uma conta de teste em disco
descartável. Após novo boot, o kernel abriu o banco protegido, rejeitou a
senha incorreta e emitiu uma sessão Argon2id para a senha correta.
O provisionador offline `carlio-account` adiciona contas sem privilégios
à imagem dedicada com overlay. Ele recebe a senha pela entrada padrão e
grava somente o hash Argon2id com salt aleatório. Use com a VM desligada:

```bash
python3 scripts/provision_storage.py dados.raw --vfs
cargo build --bin carlio-account
IFS= read -rs -p 'Senha: ' senha
printf '%s\n' "$senha" | target/debug/carlio-account dados.raw operador 1000 1000
unset senha
```

O provisionador também aceita até oito GIDs suplementares após o GID primário.
Cada conta precisa de um UID próprio. No console serial administrativo, use
`login operador` e digite a senha no prompt sem eco. A conta de teste do boot
fica reservada. A sessão usa UID, GID e grupos do banco protegido e aplica
`umask 077` a arquivos novos. Os comandos disponíveis são `id`, `ler`,
`criar`, `gravar` e `sair`. As alterações usam o overlay persistente.
Ao sair, o console retorna ao prompt administrativo. Restrinja o acesso à
porta serial e ao console do hipervisor.

`rede-status iniciar` habilita um diagnóstico UDP na porta 7704. Um cliente
na mesma sub-rede pode enviar `STATUS` e receber `OK`. O serviço começa
desativado, para com `rede-status parar` e deixa de responder ao expirar a
concessão DHCP. Ele não recebe senhas nem expõe dados do sistema.

O cenário `--account-provisioner target/debug/carlio-account` de
`scripts/test-persistence-qemu.py` exercita duas contas, valida senha
incorreta, comprova a negação de leitura entre UIDs e do banco protegido,
reinicia a VM para reler o arquivo e consulta o serviço UDP por um
encaminhamento restrito ao loopback do host.

**Incremento host (2026-11-15):** o VFS já aplica bits POSIX `rwx` por
owner/group/other, grupos suplementares, `umask`, herança setgid, busca em
componentes de caminho, `chown` restrito a root e execução com bit `x`. O
catálogo usa grupos da sessão para autorizar o programa. São contratos de
biblioteca host e não equivalem à aplicação dessas permissões pelo kernel.
Persistência, operações de arquivo, ACLs e enforcement em processos/syscalls
continuam pendentes. Evidências: [relatório de segurança](../reports/fase-3-seguranca.md).

Atualização: operações host `read_file_as`/`write_file_as` armazenam conteúdo
inline limitado a 16 KiB por arquivo e aplicam permissões POSIX por credencial.
Mounts e armazenamento real seguem pendentes; enforcement no kernel foi
demonstrado somente para concessão/negação de `openat` no fixture descrito a
seguir.

**Prova negativa CPL3 (2026-11-16):** a fixture executa como UID/GID 1000;
`openat` lê arquivo permitido e recebe `EACCES` ao abrir arquivo root-owned
modo `0600`. O smoke exige o marcador em BIOS/UEFI local e NAS/KVM. É evidência
de enforcement no dispatcher para esta operação e fixture, não de login,
persistência, auditoria durável ou autorização geral. Consulte o [relatório e
logs da prova](../reports/fase-3-seguranca.md#correcao--negacao-posix-em-syscall-cpl3--2026-11-16).

**Incremento de namespace (2026-11-16):** VFS cria a hierarquia FHS e mantém
mounts para FAT32, ext4, proc e dev, com validação de paths, mount
root-only, opções, seleção específica e delegação de leitura a backends para
FAT32/ext4. A delegação ainda é uma API sem descoberta de partição
ou dispositivo no boot; os leitores FAT32/ext4 são parciais e somente leitura.
ABI Linux `SYSCALL`/dispatcher já está ligada ao contexto de processo para a
fatia implementada. Pacotes Arch seguem em
inspeção `.PKGINFO`, sem extração/transação; a ABI segue insuficiente para
executar pacman ou binários Arch. Evidência: [relatório mounts e namespace](../reports/fase-4-mounts-interoperabilidade.md).

**VFS no kernel:** o boot monta ext4 ou FAT32 via AHCI e encaminha mutações
ao overlay, que pode ser persistente em disco provisionado. O VFS montado
aplica permissão de busca por diretório, incluindo grupos suplementares.
O smoke com UID 1000 confirma a negação em `access`, `openat` e
`execve`; os testes também exercitam o caminho permitido em CPL3.
Consulte o [relatório do VFS](../reports/fase-4-mounts-interoperabilidade.md).

**Autenticação na prova CPL3:** o kernel valida uma conta de teste com
Argon2id, exige a rejeição de uma senha incorreta e usa UID/GID da sessão
para autorizar o carregamento do ELF no VFS e executar a tarefa em um CR3
próprio. O smoke exige a emissão da sessão e a negação de acesso ao arquivo
root-owned modo `0600`. A conta existe em memória para a prova de boot.
O banco de contas protegido em disco, o login interativo e o catálogo no
runtime continuam pendentes.

**Incremento de rede (2026-11-16):** driver Intel 82574L/QEMU (`8086:10d3`)
com filas DMA em polling TX/RX e DHCPv4 DORA aprovado no QEMU. O dispatcher
Linux liga `socket`, `bind`, `listen` e `close` a uma tabela bounded IPv4
TCP/UDP por processo, com colisão de portas e restrição de portas privilegiadas.
O módulo de rede codifica e decodifica segmentos TCP/IPv4, com verificação de
comprimento e checksum. Durante uma concessão DHCP válida, o PIT processa
um lote limitado da Intel 82574L por tick sem esperar por DMA. A consulta
DNS em primeiro plano detém acesso exclusivo às filas durante a transação.
O TCP passivo IPv4 aceita conexões unicast da LAN com janela e filas fixas,
reenvio de SYN e dados, e encerramento por FIN. O diagnóstico UDP continua
opt-in. O teste `scripts/test-tcp-qemu.py` confirmou handshake, entrega e
envio de dados em CPL3 e FIN em BIOS e UEFI. A ABI oferece `accept`,
`accept4`, `read`, `write`, `sendto`, `recvfrom` e `poll` para
essa rota. O TCP de saída usa `connect` IPv4, porta efêmera ou porta já
vinculada, e ARP para o destino local ou o gateway do DHCP. O handshake
de saída tem timeout. `accept`, `accept4`, `read`, `write` e `poll`
cedem a CPU ao escalonador quando precisam esperar. O caminho de
`sendto` e `recvfrom` retorna `EAGAIN` quando a operação não está pronta.
A compatibilidade de `SO_ERROR` e a validação física seguem pendentes.
O boot consulta via ARP o gateway anunciado por DHCP e valida a resposta
Ethernet/ARP. O smoke em QEMU BIOS e UEFI exige confirmação de DHCP e ARP.
O diagnóstico DNS usa a máscara e a rota padrão do DHCP para selecionar o
próximo salto ARP e transmitir UDP/IPv4 com checksum. Em BIOS e UEFI no QEMU,
o diagnóstico executou, mas a consulta NS da raiz expirou. A resolução de nomes para aplicações também está disponível pela ABI nativa.
O console autenticado inicia e lista serviços ELF em segundo plano e
interrompe processos pelo PID. A parada recolhe os recursos do processo
antes de permitir a reutilização da vaga. O teste TCP cobre autorização
de parada, encerramento de conexão e novo processo na mesma porta.
Seguem pendentes os servidores SSH/SFTP e SMB, os drivers físicos
RTL8111/I219 e a validação em hardware. Veja o
[roteiro de reprodução no NAS](TESTES-NAS.md).

**Revalidação NAS/KVM (24/11/2026):** BIOS e UEFI passaram via
`nas-manjaro` (`192.168.50.10`). Ambos confirmaram DHCPv4, ARP do gateway,
rejeição da senha incorreta, emissão da sessão Argon2id da conta de teste e
negação de `openat` em CPL3. A consulta DNS NS da raiz terminou sem resposta
válida nos dois boots. O acesso pelos três aliases SSH anteriores falhou.
A revalidação em VM foi concluída. O aceite do bloco 4 segue aberto.
[Log BIOS](../reports/logs/bloco-4-revalidacao-nas-20261124-195431-qemu-kvm-bios.log) ·
[Log UEFI](../reports/logs/bloco-4-revalidacao-nas-20261124-195431-qemu-kvm-uefi.log).

**Diagnóstico DNS A:** o boot agora consulta `example.com` usando o servidor
do DHCP. O teste host cobre uma resposta com nome comprimido, transação
incorreta, registro truncado e referência inválida. Os smokes locais em
BIOS/UEFI passaram, com DHCPv4 e ARP, mas a consulta A terminou sem resposta
válida. O parser agora segue aliases CNAME comprimidos dentro da resposta
e limita a profundidade de resolução.

Na sessão autenticada, `resolver NOME` consulta o DNS anunciado na concessão
DHCP vigente. O driver usa uma espera de até dois segundos para a resposta,
medida pelo PIT, e recicla descritores RX com erro. O relógio monotônico
preserva a idade da concessão quando o watchdog é reinicializado. A captura
QEMU mostrou o envio da consulta a `10.0.2.3:53` e um ICMP de porta
inacessível. O teste de contas em BIOS e UEFI no NAS confirmou que a sessão
retorna ao prompt após a falha do DNS e que o serviço UDP continua operável.
Em QEMU local, um resolvedor isolado retornou `192.0.2.42` para `example.com`
em BIOS e UEFI, com verificação exata por `--dns-address` no teste de contas.
Processos CPL3 têm a extensão `carlio_resolve_ipv4`, que valida buffers de
usuário e consulta o servidor DNS anunciado via DHCP com ID e porta
aleatórios. Em QEMU TCG com BIOS e UEFI, um ELF em CPL3 recebeu
`192.0.2.42` de um resolvedor isolado, verificou os quatro octetos e
recebeu `EAGAIN` ao consultar novamente de imediato. A resolução padrão
por `getaddrinfo` em aplicações Arch/Ubuntu segue pendente.
[Contrato da chamada](KERNEL_ABI.md#resolução-ipv4-para-aplicações-carlio-os).

Na sessão serial autenticada, `executar /CAMINHO [ARGUMENTOS]` carrega
um ELF do VFS em CPL3 com UID, GID, grupos suplementares e umask 077 da
sessão. O processo usa o console em primeiro plano, recebe até sete
argumentos separados por espaços e devolve o status ao prompt. O kernel
recolhe os recursos da tarefa após saída ou exceção. O teste de sessão com
conta provisionada usa executáveis instalados no overlay persistente.

O NAS usa uma interface física Realtek RTL8111/8168. A VM usa a Intel 82574L
emulada, que tem suporte no driver atual. A validação física no NAS depende
de um driver Realtek ou de uma interface suportada.

O diagnóstico OpenSSH do bloco 4 revelou duas falhas na etapa de memória.
A liberação de uma tabela vazia espera a invalidação SMP após remover a
entrada pai, inclusive no rollback da criação de tabelas. A preparação das
três tarefas de teste no boot agora executa em pilha dedicada de 128 KiB.
O prólogo compilado da preparação reservava aproximadamente 24 KiB na
fatia de interrupção de 16 KiB, sobrepondo as fatias usadas por interrupções
aninhadas. Ver [procedimento de testes no NAS](TESTES-NAS.md).

**Pendências de aceite do bloco 4**

- [x] Contas protegidas em disco disponíveis ao console serial.
- [x] Login interativo no console serial com identidade POSIX.
- [x] Serviço UDP de diagnóstico com início e parada.
- [x] Início de processos de usuário a partir da sessão autenticada.
- [x] Supervisão de processos TCP em segundo plano a partir da sessão autenticada.
- [ ] Resolução DNS para aplicações.
- [ ] Transporte de sockets (`accept`, `connect`, `send`, `recv`).
- [ ] Serviço SSH/SFTP reiniciável.
- [ ] Serviço SMB reiniciável.
- [ ] Validação da rede em hardware físico.

O TCP IPv4 já cobre conexão ativa e passiva, leitura, escrita, fechamento
parcial e espera no escalonador. A prova com cliente independente passou
em BIOS e UEFI no KVM. O teste do OpenSSH alcançou o processo
`sshd-session` via `ppoll`, `clone` e aliases de descritores. O aceite
ainda exige cliente SSH autenticado, SFTP, SMB e reinício dos serviços
preservando as autorizações do VFS. [Procedimento e evidências](TESTES-NAS.md)


### 5 — ABI Linux e userlands Arch e Ubuntu

O contrato versionado proposto para integração do pegasusDS está em
[`KERNEL_ABI.md`](KERNEL_ABI.md), com dircache, auditoria e threat model em
documentos próprios. A crate local `libcarlio` ainda não tem transporte de
syscall e a fase permanece aberta; estado e gates em
[`fase-5-pegasusds.md`](../reports/fase-5-pegasusds.md). O dircache opt-in
respondeu consultas locais em CPL3 em uma prova de desenvolvimento em
BIOS e UEFI. A homologação da integração com revisões publicadas continua
aberta. [Evidências do perfil de serviço](../reports/validacao-dircache.md)

Implementar a ABI necessária por fatias: ELF dinâmico x86_64, syscalls e
semântica de processos, sinais, `mmap`, `clone`, `futex`, threads, relógio,
pseudo-filesystems e interfaces de dispositivo. Validar primeiro libc e
ferramentas pequenas; avançar para systemd somente após seus requisitos serem
atendidos. As bases de userland previstas são Arch Linux e Ubuntu sobre a mesma
ABI do kernel CarlioOS. pacman/ALPM e APT/`.deb` terão integração separada.
O console interativo de usuário será zsh quando a ABI suportar seus requisitos;
se essa fatia atrasar, desenvolver um shell Rust com sintaxe/comandos zsh e
compatibilidade de plugins declarada individualmente. O shell serial atual
permanece console de diagnóstico do kernel, sem ser contado como userland.
Adicionar suporte separado para `.deb`, `.rpm`, AppImage, Flatpak (incluindo
Flathub como origem de aplicações), Snap e `.exe`/PE. Para cada formato, medir
separadamente inspeção, instalação, resolução de dependências, execução,
sandbox e atualização/rollback. `.exe` requer uma camada de compatibilidade
Windows ou virtualização; reconhecer o formato não implica executar o programa.
Scripts de instalação privilegiados exigem sandbox/política explícita.

**Aceite:** matriz pública de syscall/programa e formato/operação; ferramentas
base Arch executadas; um pacote representativo de cada formato suportado passa
instalação e verificação, e seus executáveis passam testes de runtime e
isolamento; pacote inválido/repositório não confiável recusados; rollback
comprovado. Compatibilidade será declarada por formato e operação, sem inferir
execução a partir da instalação do pacote. A matriz detalhada de formatos,
operações e pré-requisitos está em [MATRIZ-PACOTES.md](MATRIZ-PACOTES.md).

No primeiro incremento (2026-11-15), o dispatcher tinha contratos para `close`,
`lseek`, `mmap`, `munmap` e `brk`; parser com PIE `ET_DYN` e load bias. O
loader agora aplica `R_X86_64_RELATIVE` em static PIE; dependências, símbolos,
PLT e interpretador dinâmico permanecem sem suporte. Há snapshots de leitura
para `/proc` e `/sys`. Os
VMA por processo agora integra `mmap/munmap/brk` ao ownership das folhas e às
page tables; a prova CPL3 aloca, grava e libera uma página anônima. Mapeamentos
de arquivo/compartilhados e cobertura CPL3 para `brk` seguem pendentes, e os
snapshots ainda não estão montados no VFS. Os modelos host também verificam duas tabelas de página isoladas com a mesma
VA e, historicamente, persistência de snapshot Hermione em imagem descartável. A entrada
MSR/LSTAR já despacha `SYSCALL` em processos CPL3; `getpid`, `exit`,
`getuid/euid/gid/egid`, `getgroups`, `write` para serial e recusa de destino
inválido em `read` passaram probe BIOS/UEFI local e NAS/KVM. O smoke envia um
byte serial após o aviso do kernel e verifica `read(0)` positivo em CPL3, também
em BIOS/UEFI local e NAS/KVM. O backend por processo faz `mmap/munmap`
anônimo privado com alocação/rollback de frames; `brk` está ligado ao mesmo
estado VMA, mas ainda sem probe CPL3 dedicado. `read` não abre arquivos pelos
backends montados. Leitores de metadados cobrem `.PKGINFO` Arch
e `control` Debian/Ubuntu. As duas rootfs ainda estão pendentes. A ISO do NAS
fica condicionada à conclusão da base Arch. NICs RTL8111/I219-LM estão
identificadas; drivers, TCP/IP, DNS e serviços seguem pendentes.

**Prioridade atual — dispatcher inicial:** manter uma ABI Linux compartilhada
por Arch e Ubuntu. O primeiro gate cobre chamadas de identidade, saída e
console com ponteiros validados e leitura serial positiva/negativa em CPL3;
leitura de arquivos está conectada ao VFS inline. Ainda falta rotear descritores
para backends mounted. `mmap/munmap` anônimo privado já mapeia páginas próprias;
`brk` está conectado ao mesmo VMA/page table, mas falta probe CPL3 dedicado.
Mapeamentos de arquivo/compartilhados, runtime geral, libc/rootfs e linker
continuam pendentes.

**Gate Arch/Plasma:** a syscall `uname` foi adicionada com o layout Linux
x86_64 de seis campos de 65 bytes e validação de ponteiro de saída. Isso é
compatibilidade básica para ferramentas que consultam a identidade do sistema;
não habilita pacman, instalação da base Arch ou Plasma. O loader também aplica
`R_X86_64_RELATIVE` a static PIE, um planejador host ALPM resolve dependências
nomeadas/versionadas em ordem topológica. O antigo snapshot VFS em Hermione foi
removido do boot corrente; rootfs ext4/FAT32 e mounts de volumes ainda não foram
integrados. Isso não é instalação: ainda faltam linker e
relocations dinâmicas, `execve` genérico,
extração/transações ALPM, libc e validação de binários reais; o resolvedor não
cobre toda a semântica libalpm (`vercmp`, `provides`, conflitos).
Permanecem syscalls/infraestrutura de threads, `futex`, sinais, relógio,
dispositivos gráficos/input, compositor e DBus. Plasma/SDDM não está instalável
nem executável nesta etapa.

Histórico: dispatcher host-testável cobre `read` com retorno parcial, EOF e
erros. A camada kernel fornece entrada serial em `fd 0`; o VFS corrente mantém
alterações em RAM. Backends mounted ext4/FAT32 ainda não estão conectados às
syscalls Linux.

**Evidência atual (2026-11-24):** a prova de `execve` a partir de ext4
valida `mkdir/openat/writev/pread64/fchmod/fsync/fstat/newfstatat/unlink/rmdir` e
retornos negativos da ABI em CPL3. A variante PIE executa um interpretador
`PT_INTERP` de teste e verifica `AT_BASE` e `AT_ENTRY`. As duas variantes
passaram em BIOS e UEFI local e no NAS/KVM. O bootstrap preparou Arch com
zsh e Ubuntu Base no host com validação de origem. O aceite continua aberto
para glibc, mapeamento de arquivos, ferramentas reais em CarlioOS e
instalação de pacotes com isolamento e rollback no alvo.
A prova CPL3 exercita também `O_CLOEXEC`, `AT_FDCWD` passado como `int`
e a preservação da posição de leitura em `pread64`.
[Resultados da ABI de arquivos](../reports/fase-4-aplicacoes-linux.md#correção--abi-de-arquivos-para-o-carregador-do-ubuntu--2026-11-24).
[Evidências](../reports/fase-4-aplicacoes-linux.md#correção--abi-vfs-pt_interp-e-bootstrap-de-userlands--2026-11-24).

O estado x87/SSE passou pela prova de reinicialização em `execve` e
preservação em CPL3, em BIOS e UEFI local e no NAS/KVM. O carregador real
do Ubuntu avançou além da instrução que causava `#UD`. O teste ainda
expirou antes de confirmar a execução do `true`.
[Evidências](../reports/fase-4-aplicacoes-linux.md#correção--estado-x87-e-sse-por-tarefa-cpl3--2026-11-24).

O fallback de `access()` para o rootfs montado libera o lock do overlay
antes de consultar o disco. O carregador Ubuntu passou dessa chamada e
encontrou chamadas ainda incompatíveis para abrir bibliotecas e emitir o
diagnóstico. [Evidências](../reports/fase-4-aplicacoes-linux.md#correção-de-access-no-rootfs-montado--2026-11-24).

### 6 — Interface, desktop e agentes

Entregar primeiro console/administração headless para o NAS, depois login
gráfico. SDDM, KDE Plasma e componentes visuais inspirados em Budgie/Omarchy
dependem de ABI Linux suficiente, DBus, PAM, compositor, GPU/input e áudio.
Catálogo e loader de apps devem culminar em execução real com permissões. Agente
ChatGPT requer rede/TLS e credencial fornecida pelo usuário; Ollama requer
endpoint local/remoto configurável. Nunca embutir chaves no kernel. Gerenciador
de arquivos e protocolos remotos entram após VFS, permissões e rede.

**Aceite:** login gráfico e sessão recuperável; programas da matriz executados;
operações de arquivos respeitam permissões; conectividade e falhas de
autenticação testadas. Windows Mode em VM licenciada/AD, ARM64 e desktop completo
são expansões posteriores, fora do gate do primeiro beta NAS.

### 7 — Instalador e ISO beta do NAS

Somente após os gates necessários: criar ISO reproduzível, instalador com
prévia, identificação de modelo/capacidade/partições, seleção explícita,
confirmação digitada, proteção contra disco de boot e preservação padrão de
discos de origem. Incluir modo diagnóstico headless, recuperação, atualização e
rollback. Testar em discos virtuais descartáveis e depois hardware equivalente
ao alvo.

**Aceite de saída:** instalação e recuperação repetíveis em BIOS/UEFI; boot
pós-instalação; kernel e userland Arch mínimos; pacman dentro da matriz
suportada; armazenamento e rede requeridos pelo NAS; contas/permissões; logs;
atualização/rollback; teste negativo que prova que discos não selecionados e o
disco de boot não são alterados. Só então publicar como beta instalável para
avaliação. O uso como sistema base do NAS aguarda validação no hardware e
backup restaurável dos dados.

Para ensaio em VM, `scripts/install-virtual-image.py ISO DESTINO` mostra os
caminhos, o tamanho e o SHA-256 da mídia. A opção `--apply --sha256 HASH`
exige um hash previamente autenticado e a confirmação digitada do destino.
Publica uma imagem raw nova após verificar a cópia e sincroniza o diretório
de destino antes de confirmar sucesso. Cada versão pode ocupar
um arquivo independente, permitindo selecionar a imagem anterior na VM.
O instalador de discos físicos, Secure Boot e o rollback transacional da
userland continuam pendentes.

## Itens fora do caminho crítico do primeiro beta

- KDE Plasma/SDDM completos, Windows Mode/AD e agente corporativo em VM.
- ARM64, Bluetooth, Wi-Fi, áudio, FTP e protocolos de desktop não necessários à
  operação headless do NAS.
- SQLite integrado, até filesystem, allocator e isolamento estarem prontos.
- Suporte geral a todos os formatos de pacotes e programas Linux/Windows.

### Plugins e bibliotecas por etapa

- `embedded-graphics`: adaptador opcional `graphics` sobre framebuffer validado;
  não implementa modesetting nem driver Intel.
- `embedded-io`: avaliar ao estabilizar contratos de streams para serial e I/O.
- `acpi`: etapa 1, após mapear tabelas com segurança; nunca tratar endereço
  físico como ponteiro virtual.
- `virtio-drivers`: etapas 1/3, após DMA, BARs, interrupções e ownership.
- `smoltcp`: etapa 4, após NIC e buffers; fornece protocolos, não driver Ethernet.
- `wasmi`: userland nas etapas 4/6, após processos, VFS e limites de recursos;
  plugins não executam em ring 0.

Nesta revisão, somente `embedded-graphics` está integrado ao código. Os demais
permanecem vinculados às etapas e pré-requisitos acima.

### 8 — Compatibilidade nativa com aplicações Windows (pós-beta)

Meta: executar aplicações Windows x86_64 selecionadas diretamente no userland
CarlioOS. A compatibilidade PE/COFF e Win32/NT ficará em userland. O serviço de
[Registro](REGISTRO-WINDOWS.md) ficará em uma VM dedicada, com acesso por um
canal privado mediado pelo kernel. O binário convidado, o protocolo, o broker
e um supervisor QEMU de referência em Linux estão implementados. A integração
nativa depende do gerenciador de VMs do CarlioOS, de um transporte autenticado
entre kernel e guest e da ligação dos imports Win32 ao broker.

**Aceite:** carregador PE validado, APIs documentadas e matriz de aplicações
com testes positivos/negativos. Ver
[relatório da meta](../reports/fase-8-aplicacoes-windows-nativas.md).

Incremento atual: `src/userland/windows.rs` valida PE32+ AMD64 com limites
fixos e prepara cabeçalhos e seções em memória, rejeitando sobreposições.
Relocação, imports, mapeamento em CPL3, APIs Win32/NT e execução de `.exe`
permanecem pendentes.

Esses itens continuam objetivos possíveis, mas não devem atrasar armazenamento
seguro, rede, userland Arch mínima e instalador confiável.
