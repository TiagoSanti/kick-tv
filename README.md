# Kick TV para Samsung Tizen

![Kick TV Banner](assets/kick-tv-banner.png)

Protótipo Tizen para assistir a canais da Kick em uma Samsung Smart TV, com latência baixa (~3 s atrás do ao vivo no aparelho de teste).

O projeto está em fase de validação técnica e **não é um aplicativo oficial da Kick**.

## Como funciona

![Tela inicial do Kick TV com o campo do canal vazio e focado](assets/kick-tv-home.png)

- A tela inicial começa com o campo do canal vazio. Depois que você iniciar um canal, o nome fica salvo no armazenamento local daquele aparelho e reaparece nas próximas aberturas.
- **Abrir direto no último canal** (ligado por padrão): ao abrir o app, o último canal assistido começa sozinho. O botão fica logo abaixo do campo do canal (↓ para chegar nele, OK para ligar/desligar).
- Ao confirmar o canal, o app consulta `https://kick.com/api/v2/channels/{canal}/livestream` e procura o endereço HLS (`.m3u8`) retornado pela Kick.
- A transmissão é reproduzida com [hls.js](https://github.com/video-dev/hls.js) (incluído em `kick/vendor/`) sobre o `<video>` da TV via MSE, com áudio habilitado. Se o hls.js não estiver disponível ou falhar de forma irrecuperável, o app cai para o player HLS nativo.
- A compatibilidade depende de o canal estar ao vivo, da resposta da API e do suporte do firmware da TV ao fluxo de vídeo e áudio recebido.

O endpoint consultado é interno e não constitui uma API oficial para integração de terceiros. Os [Termos de Serviço para desenvolvedores da Kick](https://dev.kick.com/terms-of-service) exigem o player incorporado para conteúdo de vídeo e autorização prévia por escrito para usar outro player. A reprodução nativa permanece experimental e não deve ser distribuída sem essa autorização.

## Controles

- O foco inicial fica no campo do canal. Digite o nome e pressione **OK/Enter** para iniciar a reprodução.
- Durante a reprodução, **RETURN/Back** volta à tela inicial.
- Durante a reprodução, **↑** mostra/esconde o contador de atraso e **→** pula para o ao vivo.
- Na tela inicial, **↓** leva ao botão "Abrir direto no último canal" e **↑** volta ao campo.

## Atraso em relação ao ao vivo

Medições numa UN50DU7700 (Tizen 9.0 / Chromium 120), canal ao vivo em 1080p60:

| Configuração | Atraso real | Observação |
|---|---|---|
| Player nativo do Tizen | ~23 s | começa ~19 s antes do fim da playlist (3 × `TARGETDURATION` = 18 s) |
| Player nativo + saltos/aceleração | pior | ignora `playbackRate` e congela depois de qualquer salto até ter ~13 s de buffer |
| hls.js, alvo 3–4 s | ~4,3 s | piso: só usa segmentos já publicados |
| **hls.js + prefetch, alvo 5,5 s (padrão)** | **~3 s** | sem travadas, 1080p |

Por que cada peça existe:

- **hls.js no lugar do player nativo**: o nativo não deixa controlar o buffer. Com MSE, o hls.js mantém a reprodução perto do fim da playlist (na TV, `playbackRate` funciona com MSE, mas não no player nativo).
- **Aceleração com histerese, não a do hls.js**: o controle de velocidade do hls.js alternava 1x/1,05x várias vezes por segundo em volta do alvo (366 trocas em 15 min), e cada troca causa falhas no áudio da TV. Ele fica desligado (`maxLiveSyncPlaybackRate: 1`); o watchdog acelera para 1,1x só quando o atraso médio passa 1,5 s do alvo, volta a 1x a 0,3 s do alvo e espera 10 s antes de acelerar de novo. Medido: 0 trocas em 2 min estável; um atraso forçado de 7,4 s voltou a 2,7 s com só 2 trocas.
- **Prefetch**: a Kick usa Amazon IVS, que lista os segmentos ainda em produção como `#EXT-X-PREFETCH`. Um loader de playlist converte essas linhas em segmentos normais e a CDN os entrega enquanto são gerados. Isso tira ~1,5 s.
- **Qualidade fixa na maior variante**: segmentos em prefetch chegam no ritmo da própria transmissão, e o hls.js interpretava isso como rede lenta, caindo para 360p. Com prefetch o app fixa a maior qualidade e desce um nível a cada 3 travadas.
- **Alvo de 5,5 s**: com prefetch, a medida de atraso do hls.js não cai abaixo de ~5,8 s (parte da borda ainda está sendo produzida). Alvos menores fazem o hls.js acelerar sem parar, esvaziar o buffer e travar.

### Recuperação automática durante a live

A cada segundo um watchdog verifica a reprodução:

- **Atraso acima de 12 s por 3 s seguidos** → pula para o ponto de sincronia do ao vivo.
- **Imagem congelada** (vídeo tocando mas `currentTime` parado): com 5 s, recarrega e pula para o ao vivo; com 12 s, reconecta do zero (busca um link novo na Kick).
- **Pausa inesperada** → retoma.
- **3 erros de rede em 30 s** (por exemplo, token expirado ou fim/recomeço da transmissão) → reconecta do zero.
- **Volta do segundo plano** (tecla Home) ou **volta da internet** → reconecta.
- O hls.js soma 1 s ao alvo a cada travada (até +6 s) e nunca desfaz isso. Depois de 60 s sem travar, o app volta ao alvo original.

Reconexões automáticas respeitam um intervalo mínimo de 20 s. Todos os limites ficam no objeto `LIVE` em `index.html`.

### Contador na tela

Durante a reprodução, **↑** mostra/esconde o contador:

- **ao vivo**: atraso real, calculado pelo `#EXT-X-PROGRAM-DATE-TIME` do quadro na tela, corrigido pelo `SERVER-TIME` que a IVS envia (o relógio da TV de teste estava 7,5 s atrasado).
- **playlist**: distância até o fim da playlist, e o alvo atual do hls.js.
- **buffer**, **vel.** (pedida e efetiva), **travadas** e **recuperações**.

## Projeto Tizen

Há duas versões do app, com o mesmo ID (instalar uma substitui a outra naquela TV):

| Pasta | Para | Player | Atraso | Testado em |
|---|---|---|---|---|
| [`kick/`](kick/) | TVs recentes | hls.js + prefetch, 1080p | ~3 s | UN50DU7700 (2024, Tizen 9.0) |
| [`kick-legacy/`](kick-legacy/) | TVs de ~2018 | nativo, 1080p (720p se travar), sem hls.js | ~10 s | UN75NU7100 (2018, Tizen 4.0) |

Tizen 5 a 8 não foram testados; comece pela `kick/` e, se o app fechar sozinho ao tocar, use a `kick-legacy/`. Mudanças numa versão não passam para a outra: aplique nas duas quando fizer sentido.

Arquivos de `kick/`:

- `index.html`: interface, consulta do canal, controles, reprodução de vídeo e controle de latência.
- `vendor/hls.light.min.js`: hls.js 1.7.5 (Apache-2.0, licença em `vendor/hls.js-LICENSE`).
- `config.xml`: identidade do app, perfil Samsung TV, ícone e permissões de rede (`kick.com` e `live-video.net`, com subdomínios: playlists e segmentos da IVS vêm de vários subdomínios).
- `icon.png`: ícone instalado na TV.
- `.project` e `.tproject`: metadados de importação e plataforma do Tizen Studio.

`kick-legacy/` tem os mesmos arquivos, sem `vendor/`.

O manifesto define o perfil `tv-samsung` e plataforma Tizen TV 10.0 no projeto. O app pode exigir ajustes para outros firmwares.

## Abrir, empacotar e instalar

1. Abra o Tizen Studio e importe a pasta `kick` como projeto **Tizen Web Application**.
2. No Certificate Manager, selecione o perfil Samsung TV que contém o DUID da televisão. O certificado do distribuidor precisa permitir instalação nesse dispositivo.
3. Ative o Developer Mode na TV, configure o IP do computador e conecte a TV pelo Device Manager.
4. Faça o build e instale/execute o pacote assinado no dispositivo conectado.

### Subir pela linha de comando

O jeito mais simples é o script, que faz tudo abaixo e para com erro claro se algum passo falhar:

```powershell
.\scripts\deploy-tv.ps1 -Tv 192.168.0.XX                    # compila, assina, instala e abre (versão kick/)
.\scripts\deploy-tv.ps1 -Tv 192.168.0.XX -App kick-legacy   # o mesmo, com a versão para TVs antigas
.\scripts\deploy-tv.ps1 -Tv 192.168.0.XX -DebugPort 9230    # o mesmo, abrindo em modo de depuração remota
```

Parâmetros opcionais: `-App` (`kick` ou `kick-legacy`, padrão `kick`), `-CertProfile` (padrão `KickTV_Casa_Pais`, que autoriza as duas TVs de teste) e `-TizenStudio` (padrão `C:\tizen-studio`).

Passo a passo manual, com o Tizen Studio em `C:\tizen-studio` e um perfil de certificado Samsung TV criado no Certificate Manager (aqui, `KickTV_UN50DU7700`), em PowerShell:

```powershell
$tizen = 'C:\tizen-studio\tools\ide\bin\tizen.bat'
$sdb   = 'C:\tizen-studio\tools\sdb.exe'
$tv    = '192.168.0.XX:26101'   # IP da TV + porta 26101
$app   = 'C:\caminho\para\kick-tv\kick'

& $sdb connect $tv
& $tizen build-web -- $app
& $tizen package -t wgt -s KickTV_UN50DU7700 -- "$app\.buildResult"
Copy-Item "$app\.buildResult\Kick Native Diagnostic.wgt" "$app\.buildResult\KickTV.wgt" -Force
& $sdb -s $tv shell 0 was_kill tiagokick3.NativeDiag   # fecha o app se estiver aberto
& $tizen install -n KickTV.wgt -- "$app\.buildResult"
& $tizen run -p tiagokick3.NativeDiag
```

Cuidados:

- **IP da TV:** a tela "Sobre a TV" não mostra o IP. Veja em Configurações → Conexão → Rede → Status da rede → Configurações de IP, ou rode `arp -a` no PC e procure o MAC sem fio que aparece em "Sobre a TV" (com `-` no lugar de `:`).
- **Sempre rode `build-web` antes de `package`.** Sem ele, o `package` falha com "Specify location of the working directory".
- **Não instale o `.wgt` com espaço no nome.** O instalador da TV falha sem mensagem nenhuma com `Kick Native Diagnostic.wgt` (nome gerado a partir do `<name>` do `config.xml`). Por isso o comando acima copia para `KickTV.wgt`.
- Se a instalação falhar, `tizen run` abre a **versão antiga** que já estava instalada, sem avisar.

### Instalar em outra TV Samsung

O app não está na loja; cada TV precisa de um PC com o Tizen Studio **na mesma rede**:

1. Na TV nova: **Apps** → digite `12345` no controle → ligue o **Developer Mode** com o IP do PC → reinicie a TV.
2. No PC: `sdb connect <IP-da-TV>:26101` e descubra o DUID dela com `sdb -s <IP-da-TV>:26101 shell 0 getduid` (ou pelo Device Manager).
3. No **Certificate Manager**, recrie o certificado de distribuidor Samsung do perfil incluindo o DUID novo, junto com os que já existiam (exige login na conta Samsung). Um mesmo certificado pode autorizar várias TVs.
4. Rode `.\scripts\deploy-tv.ps1 -Tv <IP-da-TV> -CertProfile <perfil>`. O script já roda `tizen install-permit`, que envia para a TV a lista de aparelhos do certificado. Sem esse passo, uma TV que nunca recebeu o perfil recusa o pacote com `install failed[118012]`, mesmo com o DUID certo.

Sem o DUID no certificado, a instalação é recusada pela TV.

### TVs antigas: versão `kick-legacy/`

Testado numa UN75NU7100 (2018, Tizen 4.0 / Chromium 56):

- **hls.js derruba o app** segundos depois de se ligar ao vídeo, com qualquer configuração (prefetch, qualidade fixa, Web Worker e limite de 720p foram descartados um a um). Por isso a versão legacy não inclui o hls.js e usa o player nativo.
- **O player nativo recusa a playlist principal** ("formato não suportado"), mas toca qualquer variante entregue diretamente, inclusive a 1080p60. A versão legacy escolhe a variante (1080p; reconecta em 720p depois de 3 travadas, já que o player nativo não ajusta qualidade sozinho).
- **Atraso:** sozinho, o player nativo fica ~19 s atrás da playlist (~24 s do ao vivo) e ignora `playbackRate`. Mas, nessa TV, um salto dentro do buffer congela ~3 s e depois segue tocando. A versão legacy salta para 4 s da borda ao começar e de novo se o atraso passar de 12 s (no máximo a cada 30 s): fica a 5–7 s da playlist (~10 s do ao vivo), sem travadas em 1080p. Imagem congelada por 10 s → reconecta.
- Nessa TV, `video.buffered` para de atualizar depois de um salto; não dá para usá-lo como medida.
- O botão "Concluído" do teclado virtual envia a tecla 65376 em vez de Enter; a versão legacy aceita as duas.
- O CSS da versão legacy evita recursos que o Chromium 56 não tem (`inset`, `min()`, `gap` em flex, `place-items`).

Não há versão web para abrir no navegador da TV: a playlist principal da IVS só pode ser lida por páginas sem origem, como o app instalado, e não por sites hospedados.

### Depuração remota

Para inspecionar o app rodando na TV pelo Chrome DevTools Protocol:

```powershell
& $sdb -s $tv shell 0 debug tiagokick3.NativeDiag     # abre o app em modo debug e imprime "port: NNNNN"
& $sdb -s $tv forward tcp:9230 tcp:NNNNN
```

Depois disso, `http://localhost:9230/json` lista a página. Abra o `devtoolsFrontendUrl` no Chrome ou conecte no `webSocketDebuggerUrl` com um cliente CDP (`Runtime.evaluate`). O app expõe `window.__kick` com o rastro de eventos do vídeo (`trace`), os parâmetros de latência (`LIVE`, que valem a partir do próximo `play`), o estado atual (`state()`), a instância do hls.js (`hls()`), a latência real (`clockLatency()`) e `play(canal)` para iniciar um canal sem usar o controle.

O pacote `.wgt` é gerado pelo Tizen Studio e não é versionado: cada build deve ser assinado com o perfil local do desenvolvedor. Certificados e assinaturas locais também não fazem parte do repositório.

## Estado e limitações

- É um protótipo privado para validação em uma Samsung UN50DU7700GXZD; a reprodução pode variar por modelo, firmware, canal e estado da transmissão.
- O app não inclui player oficial incorporado, autenticação ou seletor de qualidade (com prefetch, fica na maior qualidade e desce sozinho se travar).
- A visualização de chat não está implementada. A API pública documenta envio de mensagens; o recebimento de novas mensagens é oferecido como evento webhook, que exige um endpoint público e autorização do canal. Isso requer um serviço externo ao app da TV.
- Não há garantias de que a consulta ao endpoint interno continue funcionando ou que o Tizen reproduza todos os formatos/variantes HLS.
- Não distribua o app com reprodução direta antes de obter autorização da Kick e confirmar os requisitos aplicáveis.

## Documentação consultada

### Samsung Tizen TV

- [Configuring Web Applications](https://developer.samsung.com/smarttv/develop/guides/fundamentals/configuring-tv-applications.html) — `config.xml`, permissões, recursos e política de acesso à rede.
- [Playback Using Video Elements](https://developer.samsung.com/smarttv/develop/guides/multimedia/media-playback/using-video-elements.html) — reprodução com o elemento HTML `<video>` em TVs Samsung.
- [Web Engine Specifications](https://developer.samsung.com/smarttv/develop/specifications/web-engine-specifications.html) — compatibilidade das APIs Web por versão do Tizen.
- [TV Device](https://developer.samsung.com/smarttv/develop/getting-started/using-sdk/tv-device.html) — habilitar o Developer Mode e conectar a TV ao SDK.
- [Command Line Interface](https://developer.samsung.com/smarttv/develop/getting-started/using-sdk/command-line-interface.html) — build, assinatura, instalação e execução de apps de TV.

### Kick

- [Como fazer embed da sua livestream da Kick](https://help.kick.com/pt-BR/articles/8010826-como-fazer-embed-da-sua-livestream-da-kick) — formato e parâmetros do player oficial incorporado.
- [Termos de Serviço para desenvolvedores](https://dev.kick.com/terms-of-service) — regras de uso do conteúdo de vídeo.
- [Documentação da API pública Kick](https://docs.kick.com/) — API oficial disponível para integrações autorizadas.
- [Chat API](https://docs.kick.com/apis/chat) — operações documentadas da API de chat.
- [Events API](https://docs.kick.com/events/introduction) — eventos webhook, incluindo mensagens enviadas no chat; requer URL pública para entrega.
