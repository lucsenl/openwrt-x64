# OpenWrt x86/64 — Lenovo M93 Tiny

Firmware personalizado (não oficial) para Lenovo ThinkCentre M93 Tiny, com TP-Link UE300, LuCI, SquashFS/EFI, SQM e suporte a extroot. Usa o ImageBuilder oficial, pacotes padrão do perfil generic e os adicionais de [packages.txt](packages.txt).

## Firmware validado no hardware

**OpenWrt 25.12.6 · kernel 6.12.112 · x86/64 · SquashFS Combined EFI**

- [Release validada](https://github.com/lucsenl/openwrt-x64/releases/tag/v25.12.6-build.46289654527.1)
- [Baixar imagem](https://github.com/lucsenl/openwrt-x64/releases/download/v25.12.6-build.46289654527.1/openwrt-25.12.6-x86-64-generic-squashfs-combined-efi.img.gz)
- [Notas de validação e migração](docs/release-v25.12.6.md)
- [SHA256SUMS](https://github.com/lucsenl/openwrt-x64/releases/download/v25.12.6-build.46289654527.1/SHA256SUMS)

SHA-256 da imagem: `8a92de7353a63f13f54c058b6cc2e1fceb9a65ba56aac3b742c120b565cef6e9`.

A antiga imagem 25.12.4 EXT4 permanece na raiz do repositório apenas como histórico; não é a imagem validada.

## Resultados

O problema de incompatibilidade entre block-mount e libubus observado na 25.12.4 foi resolvido nesta imagem. A migração da 24.10.7 foi validada em um Lenovo M93 Tiny: boot UEFI, LAN/SSH/LuCI, WAN PPPoE via UE300, firewall, DHCP e extroot em EXT4. Após a instalação, Control D 1.5.11 e Tailscale 1.104.7 (via fl0w1nd) foram restaurados separadamente. O proprietário testou o Exit Node com sucesso. O SQM/CAKE está ativo; acesso real à LAN pelo subnet router e desempenho sob carga ainda não foram testados.

O CI verifica integridade, layout GPT, limite do SquashFS, kernel, pacotes, ABI, block info, dependências do fl0w1nd e boot UEFI em QEMU. Novos builds continuam sendo pré-releases até validação física. O teste realizado em uma unidade não garante compatibilidade universal.

## Atualizações e recuperação

Antes de migrar, leia as [notas de migração](docs/release-v25.12.6.md). Preserve backups externos e um plano de recuperação física. Em 24.10.7 x86, não use `sysupgrade -p` para preservar partições: essa opção desativa a preservação. Confirme que a imagem e o disco têm geometria compatível, valide `sysupgrade -T` e desative o extroot antigo na cópia de restauração. Nunca misture overlays de versões distintas. O backup precisa caber na partição de boot. Control D e Tailscale/fl0w1nd são instalados separadamente, com origem e integridade verificadas; nenhuma configuração privada é incorporada.

## Automação e build local

- [GitHub Actions](https://github.com/lucsenl/openwrt-x64/actions)
- [Releases](https://github.com/lucsenl/openwrt-x64/releases)
- [openwrt.env](openwrt.env) fixa a versão e o SHA-256 do ImageBuilder oficial.

Em Linux x86_64, instale as dependências do workflow, incluindo QEMU/OVMF, e execute:

```sh
bash scripts/build.sh
```

O diretório dist/ deve estar vazio. A extração e o chroot usam sudo; o teste virtual usa uma cópia descartável da imagem. O build não grava discos físicos. As versões dos feeds podem mudar; consulte o manifesto de cada release.
