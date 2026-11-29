# OpenWrt x86/64 — Lenovo M93 Tiny

Firmware personalizado para o Lenovo ThinkCentre M93 Tiny, com TP-Link UE300 (RTL8153), LuCI e suporte a extroot. Usa o ImageBuilder oficial do OpenWrt, com pacotes padrão do perfil generic, mais LuCI e os adicionais de [packages.txt](packages.txt).

## Downloads e automação

- [Actions](https://github.com/lucsenl/openwrt-x64/actions): geração automática quando a configuração muda; também pode ser iniciada manualmente.
- [Releases](https://github.com/lucsenl/openwrt-x64/releases): builds aprovados na validação de userspace, layout GPT e boot UEFI em QEMU, publicados como pré-releases até teste físico.
- [openwrt.env](openwrt.env): versão e SHA-256 do ImageBuilder oficial. Ao atualizar a versão, atualize também o hash a partir do [repositório oficial](https://downloads.openwrt.org/releases/).

A imagem atual é **generic-squashfs-combined-efi.img.gz** (SquashFS + overlay, boot EFI). A antiga imagem 25.12.4 EXT4 permanece no histórico e na raiz do repositório; não é o firmware gerado pelo workflow.

## Validação

Em junho de 2026, o block-mount do 25.12.4 falhava ao carregar libubus.so.20251202. O build agora verifica o SHA-256 do ImageBuilder, extrai o SquashFS da segunda partição da imagem final, confirma os pacotes instalados e executa o carregador musl e block info no chroot. Qualquer falha interrompe a publicação.

A validação não substitui o boot real: não monta dispositivos do host no chroot e não comprova o funcionamento do extroot durante preinit. Os repositórios de pacotes de uma série estável podem mudar; o manifesto registra as versões efetivamente incluídas.

## Migração de serviços

A imagem inclui SQM e suas dependências, kmod-tun e utilitários de administração. O usuário optou por manter o gerenciador fl0w1nd para o Tailscale (sem pacote Tailscale concorrente na imagem) e instalar Control D 1.5.11 separadamente, após validação da origem e integridade. Nenhum estado, chave, credencial ou configuração privada é incluído no repositório.

O CI compara a geometria GPT com a release anterior de SHA-256 fixado (já comparada com o SSD durante o diagnóstico), limita o SquashFS a 40 MiB, verifica o kernel esperado e a ABI de block, tc, iptables, curl e irqbalance, e testa a inicialização UEFI com QEMU em uma cópia descartável da imagem. O resultado não comprova a inicialização no Lenovo nem a montagem real do extroot.

Para a migração remota do 24.10.7, é necessário repetir a comparação de partições e o sysupgrade -T no equipamento, validar o backup externo e desativar o extroot antigo na cópia de restauração. **Não use a opção -p**: no 24.10.7 ela desativa a preservação de partições. Não instale sem autorização explícita e sem avaliar a recuperação física.

## Testar sem alterar o SSD

1. Baixe a imagem SquashFS EFI e SHA256SUMS da release. Confirme o hash da imagem (ou baixe todos os assets e execute sha256sum -c SHA256SUMS).
2. Grave a imagem descompactada em um pendrive confirmado e inicialize em UEFI. A gravação apaga o pendrive.
3. No OpenWrt iniciado pelo USB, execute:

```sh
cat /etc/openwrt_release
apk list --installed | grep -E 'libubus|block-mount|fstools'
block info
lsblk
df -h /overlay /
```

4. Só depois de verificar o funcionamento de block, faça backup do SSD e planeje a instalação e a configuração de extroot. A montagem real deve ser confirmada após reboot: /overlay deve apontar para a partição extroot e / deve mostrar a mesma capacidade.

Não use comandos destrutivos de particionamento ou formatação no SSD sem conferir o dispositivo e fazer backup.

## Build local

Em Linux x86_64 (ex.: LMDE), instale os pré-requisitos listados no workflow e execute:

```sh
bash scripts/build.sh
```

O diretório dist/ deve estar vazio. A extração do SquashFS e o teste em chroot usam sudo. O build não grava em discos físicos.
