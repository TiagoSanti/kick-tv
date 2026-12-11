# Kick TV — notas para agentes

App Tizen (Samsung TV): a lógica está em `kick/index.html`, com o hls.js 1.7.5 em `kick/vendor/`. Não há build de front-end nem testes automatizados; a validação real é feita na TV.

## Testar na TV

Use `scripts/deploy-tv.ps1 -Tv <IP>` (com `-DebugPort 9230` para depuração remota). Detalhes no README, seções **Subir pela linha de comando**, **Instalar em outra TV Samsung** e **Depuração remota**. Pontos que custam tempo se esquecidos:

- O dispositivo de teste roda **Tizen 9.0 / Chromium 120** (o projeto declara Tizen 10, mas a TV é 9.0). MSE está disponível.
- Rode `build-web` antes de `package`.
- Instale um `.wgt` **sem espaço no nome** (o script copia para `KickTV.wgt`); com espaço o install falha em silêncio e `tizen run` abre a versão antiga.
- A TV não mostra o IP em "Sobre a TV": use `arp -a` e procure o MAC sem fio dela.
- Para medir o player, use a depuração remota e leia `window.__kick` (`trace`, `hls()`, `clockLatency()`, `state()`); `window.__kick.play('canal')` inicia uma live sem o controle. Mudanças em `__kick.LIVE` valem no próximo `play`.
- O relógio da TV de teste estava ~7,5 s errado: meça latência real com `clockLatency()` (corrigida pelo `SERVER-TIME` da IVS), não com `Date.now()`.

## Latência (já medido, não refaça às cegas)

Tabela e motivos no README, seção **Atraso em relação ao ao vivo**. Em resumo:

- O player nativo do Tizen não serve para baixa latência: ~19 s atrás da playlist, ignora `playbackRate`, congela após seek até ter ~13 s de buffer.
- Padrão atual: hls.js + loader que converte `#EXT-X-PREFETCH` (IVS) em segmentos + maior qualidade fixa + `hlsSync` 5,5 → ~3 s de latência real, sem travadas.
- Com prefetch, `hls.latency` não cai abaixo de ~5,8 s; alvos menores causam aceleração contínua e travadas. O modo `progressive` do hls.js não ajudou.
- O watchdog em `watchdog()` faz a recuperação durante a live; `recoverLatency` precisa ficar acima de `hlsSync + 6`.
- **Não reative o controle de velocidade do hls.js** (`maxLiveSyncPlaybackRate` > 1): ele troca a velocidade várias vezes por segundo e cada troca causa falhas no áudio da TV. A aceleração é feita pelo watchdog, com histerese (`catchup*` em `LIVE`).

## Versão web (avaliada e descartada)

Hospedar a página como site para abrir no navegador da TV não funciona: a API da Kick aceita qualquer origem, mas a playlist principal da IVS (`playback.live-video.net`) responde `Access-Control-Allow-Origin: null` para qualquer site, então só páginas sem origem (como o app instalado, `file://`) conseguem lê-la. Contornar com iframe isolado ou proxy seria driblar esse bloqueio e foi descartado. Para outra TV, use o deploy (README, **Instalar em outra TV Samsung**).

## Restrições

- Não versione `.wgt`, `.buildResult/` nem certificados.
- Não coloque no repositório dados que identifiquem a TV do usuário (MAC, IP, número de série, DUID).
- Veja no README as restrições de termos de uso da Kick antes de qualquer distribuição.
