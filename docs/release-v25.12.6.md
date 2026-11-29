# OpenWrt 25.12.6 — build validado no Lenovo M93 Tiny

Firmware personalizado, não oficial, baseado no ImageBuilder oficial do OpenWrt 25.12.6, x86/64, generic SquashFS Combined EFI, kernel 6.12.112.

**Imagem:** `openwrt-25.12.6-x86-64-generic-squashfs-combined-efi.img.gz` (14.373.958 bytes)

**SHA-256:** `8a92de7353a63f13f54c058b6cc2e1fceb9a65ba56aac3b742c120b565cef6e9`

## O que está incluído

LuCI, suporte ao TP-Link UE300, block-mount, EXT4/extroot, ferramentas de disco, SQM/CAKE, kmod-tun, iptables-nft, irqbalance e utilitários de administração. Consulte o manifesto e packages.txt para as versões efetivamente instaladas. Tailscale via gerenciador fl0w1nd e Control D são instalados separadamente; seus binários e configurações privadas não estão na imagem. Não inclui NetBird nem https-dns-proxy.

## Evidências de validação

- CI: SHA-256 do ImageBuilder, pacotes e ABI, geometria GPT, SquashFS de 7.972.360 bytes (limite 40 MiB), requisitos do fl0w1nd, ausência de pacotes Tailscale conflitantes, execução de block info em chroot e boot UEFI em QEMU com overlay gravável.
- Hardware: migração de OpenWrt 24.10.7 para 25.12.6 em um Lenovo ThinkCentre M93 Tiny, com boot UEFI, LAN, SSH, LuCI, DHCP, WAN PPPoE via UE300, firewall, block-mount/libubus e extroot EXT4 efetivamente operacionais.
- Pós-instalação: Control D 1.5.11 instalado com integridade verificada e filtragem confirmada; SQM/CAKE e irqbalance ativos; Tailscale 1.104.7 restaurado via fl0w1nd com identidade preservada. Exit Node confirmado em teste funcional pelo proprietário.
- Não foram comprovados o acesso real à LAN via subnet router nem desempenho do SQM sob carga. A observação de estabilidade inicial não equivale a teste prolongado.

## Migração remota

Faça backup externo verificado de configurações, estado de serviços e dados do extroot. Confirme o modo UEFI, a imagem SquashFS, o disco de boot, a geometria GPT e o espaço para restaurar o backup. Valide SHA-256 e execute sysupgrade -T com o backup de migração adequado antes de qualquer gravação.

No OpenWrt 24.10.7 x86, **-p desativa a preservação da tabela de partições**. Não use -p ou -F para esta migração. Mesmo sem -p, diferenças de geometria podem causar gravação integral do disco: pare se os mapas forem incompatíveis. A cópia de restauração deve manter o extroot antigo desativado. Não misture o overlay de versões distintas. Depois de validar o novo sistema, prepare um overlay limpo em EXT4 e preserve os dados antigos, sem formatá-los, com backup e autorização adequados. Restaure serviços externos a partir de artefatos verificados.

O teste do sysupgrade não garante boot. Um equipamento sem monitor pode exigir recuperação física se perder boot ou LAN. O resultado é específico do hardware e da configuração testados; não é garantia universal.

## Backups e atualizações futuras

O backup automático precisa caber no espaço livre da partição de boot. Guarde também um backup externo completo, imagem de recuperação e artefatos verificados dos serviços externos. Evite incluir executáveis grandes no backup de configurações se puder reinstalá-los de forma verificada. Preserve configurações, identidade dos serviços e scripts, e valide a restauração. Trate o extroot da versão anterior separadamente em cada migração.

Logs de CI, manifesto, layout e SHA256SUMS acompanham esta release. A imagem publicada é a mesma que passou pelo teste físico, sem rebuild ou alteração dos assets.
