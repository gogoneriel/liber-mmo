# Milestone 2 — Loop jogável da Guerra de Nações

Os nomes que o jogador lê estão só em [`vision.md`](vision.md): Rocket, Arbone e Uni. Os códigos `aethor` e `drakhar` continuam sendo os dois polos deste placar. Uni spawna em `(38, 1,5, 0)` e ainda não é um polo.

Campo, facções, movimento e HUD do milestone 1 continuam valendo. Este marco liga o que já está na tela: HP de verdade, um golpe corpo a corpo, morte e renascimento, captura da Relíquia Central, placar, relógio e fim de rodada. O servidor é autoritativo para combate e objetivo. Cada número abaixo é a regra do marco — o teste headless trava esses valores.

Premissas herdadas do código do marco 1, usadas por estas regras: campo 100 × 100 m com grampo em ±47 m; spawns Arbone `(0, 1,5, 38)` e Rocket `(0, 1,5, -38)`; velocidade 8 m/s; intenção de movimento a 20 Hz; cápsula do peão com 1,8 m de altura e 0,4 m de raio; relíquia na origem; porta 7777; no máximo 32 jogadores. W = −Z, S = +Z, A = −X, D = +X. A rotação só muda enquanto há direção de movimento e permanece no último yaw.

## Constantes

| Constante | Valor |
| --- | --- |
| HP máximo | 100 |
| Dano do golpe | 25 |
| Alcance | 2,5 m no plano XZ, de centro a centro |
| Arco | 120° (produto escalar ≥ 0,5) |
| Recarga do golpe | 0,8 s |
| Golpes para abater a partir de 100 | 4 (100, 75, 50, 25, 0) |
| Atraso de renascimento | 5,0 s |
| Invulnerabilidade após renascer | 2,0 s |
| Raio da relíquia | 8,0 m no XZ a partir de (0, 0) |
| Velocidade de captura, 1 / 2 / 3 / 4+ corpos | 10 / 15 / 18 / 20 pontos de controle por segundo |
| Pontos ao capturar | +5 |
| Pulso de posse | +1 a cada 10,0 s |
| Duração da rodada | 8 min (480 s) |
| Limite de pontos | 15 |
| Banner de fim | 10,0 s, depois a rodada recomeça |
| EXP por abate ou captura | 0 |

Um único relógio de simulação no servidor. Cada frame de física soma `min(delta, 0,1)` a esse relógio. Recarga, renascimento, invulnerabilidade, relíquia, pulso de posse, relógio da partida e banner usam esse relógio. O cliente não simula dano nem captura.

## Ataque corpo a corpo

O golpe é instantâneo no frame em que o servidor o aceita. Não há windup, projétil, hit frame de animação nem fila de golpes.

A ação de input `attack` está ligada à tecla **1** e ao botão esquerdo do mouse. O cliente dono do peão, no pulso (echo de tecla ignorado), envia um RPC confiável `server_attack` ao peer 1. Segurar a tecla não repete. Dois RPCs no mesmo frame viram um golpe.

O servidor aceita o golpe quando todas são verdadeiras:

- o remetente é o dono daquele peão
- a fase da partida é `em_jogo` ou `aguardando` (na fase `encerrada` o golpe é recusado)
- o peão está vivo
- o relógio de simulação é ≥ o instante do próximo golpe

Aceite consome a recarga de 0,8 s mesmo que o golpe não acerte ninguém. Recusa não consome recarga e não guarda o clique para depois. Andar e golpear no mesmo frame é permitido: o movimento do frame entra primeiro, o golpe usa a posição já integrada.

Decisão de acerto, para cada outro peão, em ordem crescente de peer id:

1. O alvo está vivo, não está invulnerável e é da facção oposta.
2. A distância XZ entre os centros é ≤ 2,5 m. Distância 0 conta como acerto.
3. O alvo está no cone da frente do atacante. A frente no XZ é `(sin(yaw), cos(yaw))`, o mesmo vetor com que o movimento grava `rotation.y = atan2(dir.x, dir.z)`. O produto escalar entre essa frente e a direção normalizada até o alvo é ≥ 0,5. Y é ignorado.

Cada alvo que passa leva 25 de dano naquele golpe (cleave). HP resultante é `max(0, hp - 25)`. HP 0 mata na hora. Não há regeneração, cura, crítico, bloqueio nem fogo amigo. Invulnerável é pulado pelo teste: não perde HP. O abatedor é o peer do golpe que levou o HP a 0.

O servidor manda a todos, em RPC confiável, o id do atacante, os ids acertados e o HP de cada um depois do golpe. O cliente pisca o corpo acertado de branco por 0,12 s. Isso é só visual.

## Morte e renascimento

HP 0 é morte imediata. Não há estado derrubado.

Durante os 5,0 s de morto:

- posição congelada no ponto da morte
- intenção de movimento descartada, velocidade zerada
- golpe recusado
- colisão do peão desligada
- não entra na contagem da relíquia
- HP permanece 0
- a tag 3D passa a `† {nome}` e o albedo da cápsula fica a 25% da cor da facção
- o ponto no minimapa fica com alfa 0,4

Ao completar 5,0 s o peão renasce no spawn da facção dele, Arbone `(0, 1,5, 38)` ou Rocket `(0, 1,5, -38)`, mesmo se outro corpo já estiver ali. Corpos podem se sobrepor. HP volta a 100, colisão liga, tag volta ao nome, e o peão fica invulnerável por 2,0 s. Durante a invulnerabilidade ele anda, golpeia e conta para a relíquia; dano recebido é 0. O visual desses 2,0 s é alfa 0,55 na malha.

Quem entra no meio da rodada nasce no spawn da facção, com 100 de HP e 2,0 s de invulnerabilidade. Desconectar remove o peão e não altera o placar.

No chat Geral, uma linha de sistema por abate, na ordem dos peer ids do golpe: `{abatedor} abateu {vítima}.`

## Relíquia Central

Substitui por completo a barra do marco 1, que dividia jogadores conectados. A população deixa de ser placar e deixa de ser objetivo.

`controle` é um float em [−100, +100], começando em 0. Positivo é pressão de Arbone, negativo é de Rocket. Depois de integrar, o valor é grampeado nesse intervalo. Posse existe só nos extremos: Arbone detém em +100, Rocket detém em −100.

Conta como dentro do raio quem está vivo (invulnerável conta, morto não conta) e com `sqrt(x² + z²) ≤ 8`. O plinto tem raio 3 m; o anel útil fica por fora da colisão.

| Situação no raio | Efeito no controle | Posse e pulso |
| --- | --- | --- |
| Só uma facção, n vivos | Move para o lado dessa facção na velocidade da tabela | Pulso corre só se já estiver no extremo |
| As duas facções com ao menos 1 | Congelado. 4 contra 1 também congela. Não há empurrão por maioria | Se já estava no extremo, a posse continua e o pulso pausa sem zerar o acumulador |
| Ninguém, controle fora de ±100 | Congelado. Barra parcial não decai | Sem posse |
| Ninguém, controle em ±100 | Permanece no extremo | A facção dona continua levando o pulso |

Velocidade por n da facção que está sozinha. A partir de 4 corpos a velocidade não sobe mais; o quinto corpo só serve para presença e contestação.

| n | Pontos de controle / s | Do 0 até o próprio extremo | Do extremo inimigo até o próprio |
| --- | --- | --- | --- |
| 1 | 10 | 10 s | 20 s |
| 2 | 15 | 6,67 s | 13,33 s |
| 3 | 18 | 5,56 s | 11,11 s |
| 4 ou mais | 20 | 5 s | 10 s |

A velocidade é a regra. O tempo da tabela é a conta `distância / velocidade` com delta, não um timer paralelo.

Captura é a transição em que uma facção **passa a** deter o extremo e o `último dono` da rodada ainda não é ela. Isso dá +5 uma vez. `último dono` começa vazio, atualiza nessa transição e só zera na rodada nova. Voltar a +100 depois de cair a +99, com o último dono ainda Arbone, restaura a posse e não dá outro +5. Levar o extremo até o lado oposto e capturar de volta dá +5 de novo.

O pulso é outro recurso. Enquanto a facção detém o extremo e o raio não está contestado, um acumulador soma o delta. Ao chegar a 10,0 s, a facção ganha +1 e o acumulador perde 10,0 (o resto fica). Contestação pausa o acumulador. Perder o extremo zera o acumulador. O frame da captura começa o acumulador em 0 e não ganha o +1 junto com o +5.

Exemplos, com a rodada já em jogo:

- Um Arbone sozinho desde o controle 0: em 10 s o controle chega a +100 e o placar fica 5–0. Em 20 s, 6–0. Em 110 s de presença exclusiva contínua, 15–0, e a rodada acaba no limite de pontos.
- Controle em +40 e as duas facções dentro: fica +40 enquanto durar a contestação, placar parado.
- Só Rocket a partir de +40, um corpo: 14 s até −100 (140 pontos a 10/s) e +5 para Rocket no frame em que chega a −100.
- Posse em +100, um inimigo sozinho entra: no primeiro passo o controle sai de 100, o pulso zera, e são 20 s até a captura inimiga.

Visual, sem asset novo: um cilindro sem colisão, raio 8, altura 0,2, em y = 0,1, alfa 0,18 na cor de quem está sozinho (ouro se ninguém ou se o controle é 0, branco 0,28 se contestado). O cristal permanece ouro fora da posse e copia a cor da facção enquanto ela detém: Arbone `(0,25, 0,5, 1)`, Rocket `(0,95, 0,48, 0,12)`.

Chat Geral na captura: `Relíquia Central capturada pelo Arbone.` ou `... Rocket.`

Enquanto a fase é `aguardando` ou `encerrada`, o controle não integra.

## Placar e fluxo da rodada

Pontos são da facção. Abater vale 0 pontos. O placar começa 0–0.

| Evento | Pontos |
| --- | --- |
| Captura (transição de último dono, acima) | +5 para quem passou a deter |
| Pulso de posse | +1 a cada 10,0 s |
| Abate | 0 |

Fases: `aguardando`, `em_jogo`, `encerrada`.

A rodada entra em `em_jogo` quando as duas facções têm ao menos um jogador conectado. Antes disso o relógio fica parado em `08:00`, a relíquia não integra e o objetivo mostra `Aguardando nações`. Movimento e golpe já funcionam. Se uma facção ficar com zero jogadores depois do início, a rodada segue.

Ordem de cada frame no servidor:

1. Movimento de quem está vivo, fora da fase `encerrada`.
2. No máximo um golpe enfileirado por peão.
3. Renascimentos cujo prazo venceu.
4. Em `em_jogo`: integrar a relíquia, pagar captura e pulso.
5. Se algum placar ficou ≥ 15: fase `encerrada`, motivo `points`. O +5 que atravessa de 14 para 19 também acaba a rodada. As duas facções não ganham pontos no mesmo frame.
6. Senão, ainda em `em_jogo`: descontar o delta do tempo. Se o tempo chegou a ≤ 0, encerrar por esta ordem: placar maior ganha, motivo `time`; placar igual e uma facção detém o extremo (mesmo contestado) ganha, motivo `relic`; placar igual e ninguém detém, motivo `draw`.
7. Em `encerrada`, contar 10,0 s e então reiniciar.

O motivo `points` ganha do relógio se os dois acontecerem no mesmo frame, porque o placar é avaliado antes de descontar o tempo.

O que o jogador vê na encerrada, painel central de cerca de 520 × 160 por cima do mundo, HUD restante visível:

| Motivo | Título | Linha de motivo |
| --- | --- | --- |
| `points`, Arbone | `Vitória — Arbone` | `limite de pontos` |
| `points`, Rocket | `Vitória — Rocket` | `limite de pontos` |
| `time` | `Vitória — Reino de {vencedor}` | `tempo esgotado` |
| `relic` | `Vitória — Reino de {vencedor}` | `relíquia na mão` |
| `draw` | `Empate` | `placar igual, relíquia neutra` |

A linha de placar é `Arbone {n} × {n} Rocket` com o placar final. O relógio congelado continua no scoreboard: no limite de pontos mostra o tempo que sobrou; no tempo, `00:00`. Uma contagem `Nova rodada em N s` desce de 10 até 1, N = teto dos segundos que faltam do banner. Chat Geral recebe a mesma frase: `Fim de rodada: vitória do Arbone (limite de pontos).` e as variantes `tempo esgotado`, `relíquia na mão`, ou `Fim de rodada: empate.`

Durante os 10 s, movimento e golpe são ignorados, a relíquia não integra, mortos continuam mortos. O chat segue aberto.

No frame em que o banner acaba, uma rodada nova: placar 0–0, controle 0, último dono vazio, acumulador 0, tempo 480 s, cristal ouro, cada peão conectado no spawn da facção com HP 100 e 2,0 s de invulnerabilidade. Chat: `Nova rodada.` Se as duas facções ainda têm alguém, a fase volta a `em_jogo`. Se não, volta a `aguardando` com o relógio parado em `08:00`. Quem estava morto entra nessa mesma reposição, sem esperar os 5 s pessoais.

O servidor escreve, para o teste:

- ao entrar em `em_jogo`: `match: start seconds=480 score_cap=15`
- ao encerrar: `match: end winner=aethor reason=points score=15-0` com `winner` em `aethor`, `drakhar` ou `draw`, e `reason` em `points`, `time`, `relic` ou `draw`. O placar é `Arbone-Rocket`.

`--match-seconds=N` só vale com `--server` e `--autotest` juntos, N inteiro de 5 a 480. Fora isso o tempo é 480. O limite de pontos não tem override: continua 15. O valor aceito vale para toda rodada daquele processo, inclusive o restart, e aparece no `match: start`.

## HUD

A disposição do marco 1 fica. Mudam os dados e o slot 1.

- Retrato: `{nome}  ·  Lv. 1`. Barra de HP é o HP do peão local, `valor / 100`. O texto é `HP  75 / 100`, inteiro. Morto mostra `HP  0 / 100`.
- MP permanece na tela, barra cheia, texto `MP  —`. Não é recurso neste marco.
- Acima da tag 3D de cada peão, uma barra de 1,0 × 0,06 m em y = 1,85, fundo escuro, preenchimento vermelho = HP / 100. Visível também com HP cheio.
- Scoreboard: os números grandes são os pontos da rodada, começando em 0. O relógio é `MM:SS` do tempo de simulação, truncado (4,9 s aparecem como `00:04`), sincronizado pelo servidor. O loop falso de 27:14 sai.
- Barra da relíquia: valor = valor absoluto do controle (0 a 100). Preenchimento azul se o controle é > 0, laranja se < 0, ouro se = 0. O texto:
  - `Aguardando nações` na fase `aguardando`
  - `Neutra` com controle 0 e sem contestação
  - `Arbone 40%` ou `Rocket 40%` enquanto um lado lidera sem deter. A porcentagem é `floor(abs(controle) + 0,5)`
  - `Contestada · Arbone 40%`, `Contestada · Rocket 40%` ou `Contestada · neutra`
  - `Arbone detém` ou `Rocket detém` no extremo
- Minimapa: círculo do raio 8 m (8/50 do raio do mapa, o mesmo fator `posição / 50` já usado) e o ponto da relíquia ouro, azul ou laranja conforme a posse. Fora da posse o ponto fica ouro.
- Slot 1 da barra de habilidades é o Golpe. Tecla visível `1`, borda `Color(1, 0,85, 0,4)` quando a recarga está em zero. Durante a recarga, uma faixa preta com alfa 0,55 cobre o slot de baixo para cima na fração `restante / 0,8`, com o restante em segundos e uma casa (`0,8`). O servidor confirma o aceite; recusa não arma essa faixa. Os slots 2–0 e as teclas 2–0 ficam como estão e não disparam ação.
- EXP: barra em 0 e texto `EXP 0%`.
- O subtítulo do menu passa a `Guerra de Nações — marco 2`.
- As duas linhas de chat de exemplo (Kael, Mira) saem. O log começa vazio e recebe as linhas de sistema deste documento.
- Os botões Bolsa, Herói, Missões, Guilda e Config continuam desligados.

## EXP

Abate vale 0 de EXP. Captura vale 0 de EXP. O nível fica 1 para todo peão, a barra fica em 0%. Subir de nível fica para outro marco.

## Autoridade e sincronização

O cliente envia intenção de movimento, pulso de ataque e chat. Posição de acerto e de captura é a posição do servidor. Não há rewind nem compensação de lag.

| RPC confiável, servidor → clientes | Quando |
| --- | --- |
| Vitais: peer, hp, vivo, invulnerável | Em toda mudança |
| Golpe: atacante, alvos, hp resultante | Em todo golpe aceito |
| Relíquia: controle, contestada, quem detém | Na hora em que contestação ou posse muda, e a 10 Hz enquanto o controle integra |
| Partida: pontos Arbone, pontos Rocket, segundos restantes, fase, motivo | A cada 1,0 s e em toda mudança de placar ou fase |

O cliente desenha esses valores. Pode contar o cooldown e o relógio no intervalo entre syncs, e encaixa de novo quando o pacote chega. O fim da rodada só existe quando a fase sincronizada é `encerrada`.

## Testes headless

`--autotest` sem `--scenario` conserva o teste do marco 1: cada cliente vê os dois peões, imprime `selftest: ok` com `players_seen=2` e sai 0. Os cenários novos são clientes headless dirigindo as mesmas teclas do jogador (`Input.parse_input_event` em W/A/S/D e 1). Um cenário navega por waypoints: segura uma tecla até uma condição de posição ser satisfeita (por exemplo, `D até x ≥ 4`), e só então passa à seguinte. O plinto da relíquia (raio 3, colidível) bloqueia a linha central, então toda travessia em z acontece com `|x| ≥ 4` e as lutas acontecem no campo aberto perto da parede de Rocket (z ≈ −40). Argumentos de cliente: `--faction=aethor|drakhar`, `--name=` (corte em 16, igual ao registro), `--scenario=`. O servidor de teste sobe com `--server --autotest`. Passar é a linha abaixo e saída 0; falha imprime `selftest: fail {cenário}` e sai 1. Orçamento é tempo de parede para o harness matar o processo.

| Cenário | O que os clientes fazem | Linha de passe | Orçamento |
| --- | --- | --- | --- |
| `combat` | Arbone: `D até x ≥ 4`, `W até z ≤ −40`, `A até x ≤ 1,0` (para em `(1,0, −40)`, de frente para −X). Rocket: `W até z ≤ −40`, `D até x ≥ −1,2` (para em `(−1,2, −40)`, de frente para +X). Distância entre eles 2,2 m, cada um de frente para o outro. Arbone aperta 1 quatro vezes, com 1,0 s entre os pulsos. Rocket não golpeia | `selftest: combat victim_hp=0 attacker_hp=100 swings=4` e a sequência de HP do alvo passa por 75, 50, 25, 0 | 30 s |
| `respawn` | Mesma coreografia do `combat` até a morte de Rocket em `(−1,2, −40)`, a 2,3 m do spawn dele. Depois Arbone anda até perto do spawn de Rocket: `S até z ≥ −38,6`, `A até x ≤ 0,6`. O cliente morto segura S durante os 5,0 s | Morte com a vítima a ≥ 1,5 m do spawn; pelos 4,0 s seguintes a posição fica a ≤ 1,0 m do ponto da morte enquanto o cliente morto segura S; o HP 100 seguinte chega entre 4,7 e 5,5 s depois do HP 0 e a ≤ 0,5 m de `(0, 1,5, -38)`; dois golpes aceitos nos 1,6 s seguintes deixam o HP em 100; um golpe aceito ≥ 2,2 s após esse renascimento deixa o HP em 75. `selftest: respawn hp=75 invuln=held` | 45 s |
| `capture` | Arbone: `W até z ≤ 4,5`. Rocket: `S até z ≥ −4,5`. Os dois ficam 3,0 s (contested). Depois Rocket sai com `W até z ≤ −20`, para o próprio lado. Arbone fica | Nos 3,0 s contestados o controle varia < 0,5 e o placar segue 0–0. Sozinho, Arbone chega a controle 100 e placar 5–0 no tempo `(100 − controle_inicial) / 10`, com folga de −0,5 s a +1,0 s. Mais 10,5 s em posse exclusiva levam o placar a 6–0. `selftest: capture control=100 score=6-0` | 40 s |
| `match-time` | Servidor com `--match-seconds=20`. Os dois conectam e ficam no spawn | `match: end winner=draw reason=draw score=0-0` e, 9,5 a 11 s depois, outro `match: start seconds=20 score_cap=15`. O título do banner no cliente é `Empate`. `selftest: match-time ok` | 40 s |
| `match-tiebreak` | Servidor com `--match-seconds=40`. Arbone captura e, no placar 5–0, sai para z ≥ 20. Rocket entra no raio e fica até o fim | `match: end winner=drakhar reason=relic score=5-5`. Título `Vitória — Rocket`, motivo `relíquia na mão`. `selftest: match-tiebreak ok` | 60 s |
| `match-points` | Sem `--match-seconds`. Rocket fica no spawn. Arbone entra no raio e fica | `match: end winner=aethor reason=points score=15-0` com tempo restante > 0. `selftest: match-points ok` | 200 s |

`match-tiebreak` é o sexto porque o desempate pela relíquia é um fim diferente do limite de pontos e do empate. O limite de pontos não é encurtado em cenário nenhum.

## Fora do escopo do milestone 2

- Slots 2 a 0, e qualquer habilidade que não seja o Golpe do slot 1.
- MP como recurso, gasto, regeneração ou poção. A barra fica decorativa.
- EXP, nível acima de 1 e atributos. A barra fica em 0%.
- Cura. HP 100 só no renascimento e no reset da rodada.
- Crítico, bloqueio, esquiva, projétil, knockback, tipo de dano e hit frame de animação.
- Compensação de lag e rewind.
- Fogo amigo, assistência, sequência de abates e K/D pessoal. Abate vale 0 ponto, e isso é regra, não recompensa adiada.
- IA de mundo, quests, NPC e diálogo. O cliente headless não é um bot dentro do mundo.
- Inventário, equipamento, loot e os botões Bolsa, Herói, Missões, Guilda e Config.
- Persistência, conta, carteira, token, contrato ou qualquer número de economia.
- Outro mapa, clima, dia e noite, pulo, mudança dos 8 m/s.
- Segunda relíquia, decaimento da barra parcial, zona de spawn além dos 2,0 s de invulnerabilidade.
- Número de dano flutuante, câmera de espectador, voz.
- Ajuste posterior destas constantes. Mudar um número é outro marco.

## English summary

Milestone 2 turns the existing miniature Nation War into a match. The server stays authoritative; clients only send movement, an attack edge, and chat. One simulation clock advances by `min(delta, 0.1)` per physics frame.

Melee is an instant swing on key 1 or left click: 25 damage, 2.5 m XZ center to center, 120° arc (`dot >= 0.5`) using facing `(sin(yaw), cos(yaw))`, 0.8 s cooldown that is spent even on a whiff, cleave every living enemy in the arc, no friendly fire. Four hits take 100 HP to 0.

Death freezes the pawn for 5.0 s (no move, no attack, no capture credit), then respawns it at the faction spawn — Arbone `(0, 1.5, 38)`, Rocket `(0, 1.5, -38)` — with 100 HP and 2.0 s of invulnerability. Invulnerable players can move, attack, and capture; they take 0 damage.

The relic is one float from −100 to +100 around an 8 m radius. Only one faction present moves it at 10 / 15 / 18 / 20 points per second for 1 / 2 / 3 / 4+ living players. Both factions present freezes it, including 4v1. Empty freezes a partial bar. A completed hold keeps ticking if the radius is empty, and the tick pauses while contested. Reaching ±100 grants +5 only when that faction is not already the round's last owner, so a tiny dip cannot farm the bonus. Holding pays +1 every 10.0 s. Kills score 0. First faction to reach 15 points ends the round; otherwise the 8:00 clock does, with a relic-hold tiebreak and a draw if scores are equal and nobody holds the cap. A 10 s banner then restarts the round on the same server.

The HUD HP bar, overhead HP bar, scoreboard, relic bar, and skill slot 1 show these rules. MP stays a full decorative bar. EXP stays 0%; kills and captures grant no experience. Headless scenarios `combat`, `respawn`, `capture`, `match-time`, `match-tiebreak`, and `match-points` drive real keys. `--match-seconds` works only on an `--autotest` server and never changes the score cap of 15. The milestone 1 `players_seen=2` check stays as the no-scenario autotest.
