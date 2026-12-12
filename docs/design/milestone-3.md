# Milestone 3 — As seis classes na arena

Tudo do marco 1 e do marco 2 continua valendo: constantes, Golpe, morte,
renascimento, relíquia, placar, relógio e os seis cenários do marco 2. Este
marco adiciona as seis classes com 30 habilidades na mesma Guerra de Nações.
A relíquia continua decidindo a rodada; abate continua valendo 0 pontos.

Registro de decisão do dono, 2026-12-03: os itens `class*` e `skill*` do
roadmap entram em escopo por decisão do operador, mesmo estando `needed` e
`next` no feed. Este arquivo é o contrato novo; o backlog registra a troca.
Malhas novas continuam fora: as cinco classes sem malha seguem
`mesh=pending` e usam o cavaleiro KayKit com variação de arma.

## Constantes por classe

Paladin mantém HP 100 para que as regras e cenários do marco 2 fiquem
exatos. Velocidade continua 8 m/s para todos; Quickstep e Polymorph são os
únicos modificadores de velocidade.

| Classe | Código | HP máx | MP máx | Arma visível |
| --- | --- | --- | --- | --- |
| Paladin | `paladin` | 100 | 60 | `1H_Sword` + `Badge_Shield` |
| Warrior | `warrior` | 130 | 50 | `2H_Sword`, sem escudo |
| Assassin | `assassin` | 95 | 70 | `1H_Sword`, sem escudo |
| Archer | `archer` | 90 | 70 | `1H_Sword`, sem escudo |
| White Mage | `white_mage` | 80 | 130 | `1H_Sword`, sem escudo |
| Black Mage | `black_mage` | 80 | 150 | `1H_Sword`, sem escudo |

| Constante | Valor |
| --- | --- |
| Regeneração de MP | 6 MP/s para toda classe, sempre, no relógio da simulação |
| Regeneração de HP | 1% do HP máximo a cada 3 s, em todo peão vivo, mesmo durante o combate |
| Alvo de TAB | inimigos vivos e não furtivos na tela, a ≤ 30 m, o mais próximo; o Tab seguinte segue a distância e volta ao primeiro |
| Alvo de Shift+TAB | aliados vivos na tela, a ≤ 30 m, a mesma ordem |
| Velocidade de flecha | 30 m/s |
| Velocidade de projétil mágico | 20 m/s |
| Janela de Parry / Sidestep | 5,0 s; expira sem anular golpe e a recarga já foi gasta |
| Recarga gasta | no aceite, mesmo se o efeito falhar (esquiva, sem alvo acertado) |

## Regras universais das habilidades

- Toda habilidade custa MP e tem a recarga da tabela. Sem GCD global.
- Aceite exige: dono do peão, fase `aguardando` ou `em_jogo`, peão vivo,
  não atordoado, não polimorfado, MP ≥ custo e relógio ≥ próxima recarga
  daquele slot. Usar qualquer habilidade ou o Golpe a partir da
  furtividade é permitido e quebra a furtividade. Recusa não
  gasta MP nem recarga. Habilidade sem alvo válido em alcance é recusa. Um
  peão invulnerável ignora o acerto inteiro: 0 de dano e nenhum efeito.
- Dano e cura em faixa são sorteio uniforme de inteiro `[mín, máx]` no
  servidor, por uso.
- Sem fogo amigo: habilidades e áreas atingem só peões de facção diferente
  do conjurador. Uni é facção como qualquer outra para este teste.
- Golpe (slot 1, 25 de dano, recarga 0,8 s) continua universal e exato do
  marco 2 para toda classe.
- Toda e qualquer condição (buff, debuff, DoT, escudos, postura,
  furtividade) limpa na morte e no reset da rodada. Invulnerável pós
  renascimento recebe 0 de dano como no marco 2; habilidades ainda custam MP.
- Dano físico: Golpe, Shield Bash, Nemesis, Slash, Charge, Armor Break,
  Shadow Step, Venom Strike, veneno (DoT), flechas e explosão. Dano mágico:
  Holy Bolt, Fireball, Shockwave e queimadura (DoT).
- Todos os efeitos rodam no relógio de simulação do servidor; tick de DoT,
  HoT e pulso é 1,0 s (Regeneration ticka a cada 2,0 s), pagamento no tick.

## Tipos de alvo

- `self`: só no conjurador.
- `enemy`: requer alvo inimigo travado a ≤ alcance no aceite.
- `ally`: alvo aliado travado em alcance se houver; senão o próprio conjurador.
- `aoe_enemy`: área no ponto de impacto, inimigos dentro do raio.
- `projectile`: viaja até `range` e some; parede e plinto (raio 3) a destroem;
  acerta o primeiro peão inimigo vivo e não invulnerável cuja cápsula toque
  a esfera do projétil (raio 0,5). Furtivo é atingido: furtividade esconde,
  não protege.

## Efeitos de condição

| Efeito | Regra |
| --- | --- |
| Stun | sem mover e sem habilidades, inclusive Golpe. Reaplicar renova duração; não acumula com root? acumula: tipos diferentes coexistem |
| Root | sem mover; habilidades funcionam |
| Slow | velocidade × (1 − valor); mesma renova com o maior valor |
| Polymorph | sem habilidades e sem Golpe, velocidade × 0,8, malha a 50%, quebra ao receber qualquer dano |
| Stealth | inimigos não veem malha, tag nem ponto no minimapa; aliados veem; TAB inimigo não travra furtivo |
| Vulnerability | +X% de dano físico recebido |
| Provoke | quem está sob Provoke de P causa −30% de dano a qualquer peão que não seja P |
| Guardian | −30% de dano recebido |
| Bless | +15% de dano físico e mágico causado |
| Quickstep | +25% velocidade e 15% de esquiva: cada acerto direto recebido tem 15% de chance de errar |
| Parry / Sidestep | anula o próximo acerto direto (dano e efeitos do golpe); não anula tick de DoT; expira em 5,0 s |
| Magic Shield | absorve até 250 de dano físico em 10 s; dano mágico passa direto |
| Mana Shield | 40% do dano recebido vira perda de MP na razão 1 MP por 1 HP, por 12 s; sem MP, sem conversão |
| DoT (veneno/queimadura) | tick de 1,0 s; quebra Polymorph; não é acerto direto (não gasta Parry/Sidestep/esquiva) |

Acertos diretos: Golpe, habilidades de dano com alvo e impacto de projétil.
Esquiva, Parry e Sidestep testam só acertos diretos.

## As 30 habilidades

Slot 1 é o Golpe para toda classe. Desde o adendo de 2026-12-05, as seis
classes ocupam as teclas 2 a 7. Os slots 8 a 0 seguem inativos. Nomes de
classe na interface: Assassin, Archer, Warrior, Paladin, White Mage,
Black Mage.

### Paladin — `paladin`

Decisão do dono, 2026-12-05: este kit substitui Shield Bash, Remedy,
Nemesis, Provoke e Guardian. Durações e recargas ficam como pedidas.
Dano, MP, alcance e raio são os números que cabem em 100 HP e 60 MP.
A evolução é uma escolha por habilidade, no menu, travada na conexão.
Sem escolha, vale a linha de base. As outras cinco classes não mudam
neste passo.

Imobilizar é root: o alvo não anda e ainda dá o Golpe e usa habilidades.
Silêncio bloqueia habilidades e não bloqueia o Golpe. Um acerto de
habilidade é um conjuro: o tick da Blade Storm não gasta a Bolha.
Invulnerável ignora o puxão inteiro.

| Tecla | Habilidade | Efeito | MP | Alvo | Recarga | Evolução |
| --- | --- | --- | --- | --- | --- | --- |
| 2 | Hook | puxa para 1,6 m à frente + root 6 s; dano 0 | 18 | enemy 12 m | 40 s | root 9 s **ou** alcance 16 m |
| 3 | Aegis | próximos 3 acertos diretos −35%, janela 10 s | 15 | self | 20 s | −50% **ou** o primeiro reflete 40% |
| 4 | Blood Pact | 50% do dano causado volta como HP por 60 s (Golpe cura 13) | 25 | self | 120 s | 90 s **ou** 70% |
| 5 | Still Field | 22 físico + silêncio 4 s, raio 4 m | 16 | self (raio 4) | 15 s | raio 6 m **ou** silêncio 6 s |
| 6 | Sanctum | 300 s: anula os próximos 6 conjuro inimigos e absorve 50 de dano físico | 40 | self | 120 s | 9 cargas **ou** absorve 90 |
| 7 | Blade Storm | 5 físico a cada 1 s por 30 s, raio 4 m; não é acerto direto | 35 | self (raio 4) | 120 s | raio 6 m **ou** 40 s |

### Warrior — `warrior`

Decisão do dono, 2026-12-05: este kit substitui Parry, Revitalize, Slash,
Charge e Armor Break. Durações e recargas ficam como pedidas. Dano, MP,
alcance e raio cabem em 130 HP e 50 MP. A evolução é uma escolha por
habilidade, no menu, travada na conexão. Sem escolha, vale a base.

| Tecla | Habilidade | Efeito | MP | Alvo | Recarga | Evolução |
| --- | --- | --- | --- | --- | --- | --- |
| 2 | Charge | avança até 1,6 m do alvo + 20 físico + stun 3 s | 16 | enemy 12 m | 20 s | alcance 16 m **ou** stun 5 s |
| 3 | War Stomp | 25 físico + stun 3 s, raio 5 m | 22 | self (raio 5) | 60 s | raio 7 m **ou** stun 5 s |
| 4 | Crushing Leap | pousa até 12 m na direção do alvo + 35 físico, raio 5 m | 24 | enemy 12 m | 40 s | raio 7 m **ou** 55 de dano |
| 5 | Second Wind | 4 de HP por segundo durante 60 s | 20 | self | 120 s | 90 s **ou** 6 de HP/s |
| 6 | Keen Edge | por 600 s: +20% de chance de crítico e crítico ×1,5 | 18 | self | 120 s | crítico ×2 **ou** +40% de chance |
| 7 | Unbreakable | limpa e deixa imune a debuffs por 10 s, você e aliados da nação a 6 m no instante do conjuro; dano direto ainda acerta | 30 | self (raio 6) | 120 s | raio 8 m **ou** 15 s |

Crushing Leap (24) e Unbreakable (30) somam 54: a barra de 50 não abre os dois no mesmo instante. Second Wind em 4 HP/s por 60 s é o pico pedido: cura mais do que um Golpe se o guerreiro ficar no efeito, e o outro minuto da recarga de 120 s fica sem ele.

### Assassin — `assassin`

Decisão do dono, 2026-12-05: este kit substitui Sidestep, Shadow Step,
Venom Strike, Quickstep e Hide. Números cabem em 95 HP e 70 MP.

Cegueira faz o acerto direto do alvo cego valer 0. Os ecos não são jogadores: não entram no placar, não registram e não seguram a relíquia. Cada eco vivo soma 50% do acerto que o assassino acerta, como físico que não é acerto direto nem conjuro. Um Golpe ou habilidade inimiga que alcança o eco mata o eco e não acerta o dono.

| Tecla | Habilidade | Efeito | MP | Alvo | Recarga | Evolução |
| --- | --- | --- | --- | --- | --- | --- |
| 2 | Shadow Blink | aparece a 1,2 m atrás + 15 físico + stun 3 s | 18 | enemy 12 m | 20 s | alcance 16 m **ou** stun 5 s |
| 3 | Vanish | furtivo 20 s; dano recebido quebra | 22 | self | 40 s | +30% de velocidade nesses 20 s **ou** 30 s |
| 4 | Blinding Powder | cegueira 5 s em raio 5 m e recuo de 6 m | 20 | self (raio 5) | 50 s | raio 7 m **ou** cegueira 8 s |
| 5 | Killer Instinct | +40% de chance de crítico por 120 s | 25 | self | 120 s | +60% **ou** 180 s |
| 6 | Adrenaline | +40% de velocidade por 30 s | 18 | self | 90 s | +60% **ou** 45 s |
| 7 | Shadow Clones | 2 ecos por 30 s; cada um soma 50% e morre em 1 acerto | 40 | self | 180 s | 45 s **ou** 3 ecos |

### Archer — `archer`

Decisão do dono, 2026-12-05: este kit substitui Dispel Shot, Explosive
Arrow, Weakening Shot, Leg Shot e Camouflage. Números cabem em 90 HP e
70 MP.

Fade quebra ao receber dano e também no Golpe ou na habilidade. A evolução escolhida viaja só no acerto que o arqueiro dá ao quebrar. Predator é a única furtividade que sobrevive a um ataque: na base anda até 3,2 m/s e continua furtivo, e o ramo de andar sobe a 4,8 m/s. A armadilha é uma só: um conjuro novo substitui a anterior.

| Tecla | Habilidade | Efeito | MP | Alvo | Recarga | Evolução |
| --- | --- | --- | --- | --- | --- | --- |
| 2 | Pinning Shot | flecha a 20 m, 12 físico + stun 3 s | 18 | enemy 20 m | 50 s | stun 5 s **ou** o impacto atordoa em 3 m |
| 3 | Arrow Rain | 28 físico instantâneo em 4 m no alvo | 24 | enemy 16 m | 50 s | veneno 6/s por 4 s **ou** slow 35% por 3 s |
| 4 | Backstep Volley | 24 físico em 5 m e recuo de 6 m | 22 | self (raio 5) | 50 s | veneno 6/s por 4 s **ou** slow 35% por 3 s |
| 5 | Fade | furtivo 20 s; dano ou ação quebra | 20 | self | 40 s | o acerto que quebra é crítico **ou** também atordoa 2 s |
| 6 | Explosive Trap | armada até 120 s aos pés; 55 físico em 5 m quando um inimigo entra | 28 | self | 120 s | veneno 8/s por 5 s **ou** slow 50% por 4 s |
| 7 | Predator | furtivo 8 s andando até 3,2 m/s; atacar não quebra | 16 | self | 60 s | andar até 4,8 m/s ainda furtivo **ou** 16 s |

### White Mage — `white_mage`

Decisão do dono, 2026-12-05: este kit substitui Holy Bolt, Cure, Magic
Shield, Bless e Regeneration. Números cabem em 80 HP e 130 MP.

Limpar tira o primeiro efeito nocivo, e atordoamento conta. O ramo de limpar tudo tira cada um. Sanctuary é um pulso de 1 s em aliados dentro do raio, no conjurador.

| Tecla | Habilidade | Efeito | MP | Alvo | Recarga | Evolução |
| --- | --- | --- | --- | --- | --- | --- |
| 2 | White Rain | 32 mágico em 4 m no alvo | 18 | enemy 16 m | 12 s | raio 6 m **ou** stun 2 s |
| 3 | Cure | cura 40 no aliado, ou em si | 24 | ally 14 m | 10 s | cura 65 **ou** também aliados a 5 m do alvo |
| 4 | Bastion | o aliado absorve 50 de dano físico por 60 s | 35 | ally 14 m | 120 s | absorve 90 **ou** o mesmo escudo nos aliados a 4 m do alvo |
| 5 | Zeal | +20% de velocidade e +15% de dano por 300 s | 30 | self | 60 s | +35% de velocidade **ou** +30% de dano |
| 6 | Cleanse | remove o primeiro efeito nocivo, inclusive stun | 16 | ally 14 m | 15 s | também cura 25 **ou** remove todos |
| 7 | Sanctuary | por 5 s, aliados a 5 m ganham 8 de HP e 6 de MP por segundo | 45 | self (raio 5) | 120 s | raio 8 m **ou** 14 de HP e 10 de MP por tick |

### Black Mage — `black_mage`

Decisão do dono, 2026-12-05: este kit substitui Mana Draw, Fireball,
Polymorph, Shockwave e o Mana Shield de 12 s. Números cabem em 80 HP e
150 MP. A classe continua Black Mage.

Miniatura guarda só o conjurador: o acerto direto desse alvo contra ele vale 0, e qualquer dano que o alvo receba acaba o efeito. Sono bloqueia movimento, Golpe e habilidades, e qualquer dano acorda. Black Rain fica no ponto em que o alvo estava; não segue o mago. Um tick dessa poça não é acerto de habilidade.

| Tecla | Habilidade | Efeito | MP | Alvo | Recarga | Evolução |
| --- | --- | --- | --- | --- | --- | --- |
| 2 | Mana Shield | por 120 s, 40% do dano vira perda de MP a 1 MP por 1 HP; sem MP, sem conversão | 40 | self | 120 s | 60% convertido **ou** 1 MP por 2 HP |
| 3 | Shrink | slow 40% e metade do tamanho por 6 s; o acerto dele contra você vale 0 | 22 | enemy 16 m | 40 s | 9 s **ou** todos a 4 m do alvo |
| 4 | Slumber Mist | sono 10 s em raio 4 m; dano acorda | 28 | self (raio 4) | 60 s | 15 s **ou** raio 6 m |
| 5 | Dark Bolt | projétil a 16 m, 28 mágico | 28 | enemy 16 m | 5 s | também slow 30% por 3 s **ou** queimadura 8/s por 4 s |
| 6 | Black Rain | poça no ponto do alvo: 6 mágico por segundo por 10 s, raio 4 m | 32 | enemy 16 m | 20 s | cada tick também slow 30% por 2 s **ou** cada tick vale 10 |
| 7 | Meteor | 55 mágico + stun 2 s em 4 m no alvo | 60 | enemy 16 m | 180 s | stun 4 s **ou** raio 7 m |

## Identidade visual sem malha nova

- Toda classe usa o cavaleiro KayKit com a arma da tabela. Nation color
  segue na tag para toda classe e no escudo quando a classe tem um (só Paladin).
- Paladino: `1H_Sword` e `Badge_Shield` visíveis, como hoje. Warrior:
  `2H_Sword` visível, `1H_Sword` e `Badge_Shield` ocultos. Demais classes:
  `1H_Sword` visível, `Badge_Shield` oculto. As malhas reais das cinco
  classes seguem `mesh=pending`.
- Abaixo do nome na tag 3D, linha com o nome da classe.
- Furtivo: cliente inimigo oculta malha, tag e ponto do minimapa.
- Polymorph: malha a 50% e tag com `(bicho)`. Atordoado: tag `(atordoado)`.
  Preso: tag `(preso)`. A tag volta ao normal quando o efeito limpa.
- Feedback: flash branco 0,12 s ao receber dano (como marco 2), faixa de
  recarga por slot, MP real. Uma linha de chat Geral por Polymorph:
  `{nome} virou um bicho.` Furtividade não gera linha: entregarla ao inimigo
  no chat entregaria a furtividade.

## Escolha de classe

- Menu: fileira de seis botões com os nomes das classes; padrão Paladin.
- Argumento headless `--class=` com o código; inválido ou ausente vira
  `paladin`. A classe viaja no RPC `register` junto de nome e facção, é
  imutável durante a conexão, sobrevive a renascimento e troca de rodada,
  e vale para Uni como para qualquer nação. Sem limite de composição.

## HUD

- Retrato: `HP {n} / {máx da classe}`; MP real `MP {n} / {máx}`, barra azul.
- Slots 2–7: nome da habilidade da classe, tecla visível, borda dourada
  pronta, faixa preta alfa 0,55 `restante / recarga` de baixo para cima só
  depois do aceite do servidor. Slots 8–0 seguem inativos.
- Barra sobre a cabeça: fração `hp / hp máx da classe`.
- Chat, minimapa, relíquia, placar e banner seguem as regras do marco 2.

## Autoridade e sincronização

O cliente envia intenção de movimento, pulso de Golpe, pulso de habilidade
`server_cast(slot, alvo)` e troca de alvo. Todo o resto é servidor:

| RPC confiável, servidor → clientes | Quando |
| --- | --- |
| Vitais: peer, hp, mp, vivo, invulnerável | Em toda mudança |
| Golpe: atacante, alvos, hp resultante | Em todo Golpe aceito |
| Habilidade: conjurador, slot, alvo, efeito resumido | Em todo aceite |
| Estado de condições: peer, lista de condições | Na aplicação, renovação e limpeza |
| Relíquia e partida | Como no marco 2 |

## Testes headless

Os cenários do marco 2 continuam com as linhas e orçamentos de lá. Os seis
cenários de classe entram com as linhas de [`classes.md`](classes.md),
orçamento 20 s, cliente único com `--class=`: cada cliente segura `W` até o
peão andar ≥ 2 m do spawn, confere classe e arma do próprio peão, imprime a
linha de passe e sai 0. Falha imprime `selftest: fail {cenário}` e sai 1.

Testes unitários: módulos estáticos puros, um teste por habilidade em
`scripts/tests/test_<classe>_kit.gd`, mais `test_class_rules.gd`,
`test_status_effects.gd` e `test_skill_engine.gd`. O teste sem cenário
continua `players_seen=2`.

## Salto — addendum de 2026-12-03

Segunda decisão do dono no mesmo dia: o marco 2 listava o pulo como fora de
escopo; o dono pediu o salto com Espaço. As regras ficam aqui e travam os
testes. `docs/design/backlog.md` registra a decisão.

| Constante | Valor |
| --- | --- |
| Gravidade | 9,8 m/s², todo frame de simulação, todo peão vivo |
| Impulso do salto | 4,5 m/s |
| Pico de um salto | 1,033 m (`impulso² / 2g`) |
| Tempo no ar | 0,918 s (`2 · impulso / g`) |
| Salto duplo | 1 salto extra no ar por decolagem (`MAX_AIR_JUMPS = 1`) |

- Tecla **Espaço**, borda de pulso, RPC confiável `server_jump`, no máximo
  um enfileirado por frame, só o dono do peão. O impulso aplica no frame em
  que o servidor o aceita.
- Aceite: vivo, fase `aguardando` ou `em_jogo`, não atordoado, não preso, não
  polimorfado. No chão, o primeiro salto sempre; no ar, um extra por
  orçamento. Pousar (`is_on_floor`) zera o orçamento.
- Controle aéreo total: a intenção continua steerando no ar na mesma
  velocidade; slow, haste e polymorph multiplicam o movimento aéreo também.
- Sem efeito em combate: todo teste de acerto é XZ e ignora Y (regra do
  marco 2). Congelado por CC não steerana, mas continua caindo.
- Assentamento: com gravidade, o peão pousa da posição de spawn travada
  (y 1,5) até o repouso em y 0,9 (meia cápsula de 1,8 m; a cápsula segue
  raio 0,4 e altura 1,8). O cavaleiro desce o offset de −0,9 para −0,3 para
  o modelo descansar exatamente onde descansa hoje. O pico máximo do salto
  duplo é ≈ 2,07 m: os muros de 4 m continuam intransponíveis.
- Cenário `jump` (cliente único, orçamento 20 s): espera o assentamento,
  registra o y de repouso, toca Espaço, toca Espaço de novo no ar, exige
  pico − repouso ≥ 1,2 m (um salto simples para no 1,033) e a volta ao chão
  (≤ 0,1 m). Linha de passe: `selftest: jump double_ok=1 landed_ok=1`.

## Mobs — addendum de 2026-12-03

Terceira decisão do dono no mesmo dia: o escopo do marco 3 excluía PvE; o
dono pediu mobs de treino para testar as habilidades em combate. Os mobs
não são nação, não são classe nova e não entram no placar, na relíquia ou
nas fases.

- **Identidade**: um mob é um peão com facção `mob`, nome `Boneco`, classe
  `warrior` reaproveitada por inteiro (cavaleiro com `2H_Sword`, 130 HP,
  50 MP). Cor de tag e ponto de minimapa: vermelho escuro
  `(0,55, 0,15, 0,15)`.
- **Postos**: três bonecos num acampamento neutro a oeste, escalonados em
  `(−36, 1,5, −12)`, `(−29, 1,5, 0)` e `(−38, 1,5, 12)` — fora do raio de
  8 m da relíquia (mesmo no limite da coleira), fora da travessia central e
  a mais de 40 m de todos os spawns das três nações.
- **Comportamento**: máquina de estados pura em `scripts/mob_ai.gd`
  (`wander`, `chase`, `windup`, `return`). Patrulha num raio de 4 m em
  volta do posto; enxerga jogadores vivos e visíveis a ≤ 10 m (ou persegue
  quem acertar de longe); corre a 0,9×; ao entrar no alcance de 2,5 m do
  Golpe, trava a direção e projeta um setor vermelho no chão por 0,6 s
  antes do golpe resolver (desviável saindo do arco; atordoamento ou
  polimorfia interrompem); larga o alvo e volta ao posto se passar de 20 m
  de distância dele.
- **Morte e renascimento**: as regras do jogador — morto 5,0 s, revive no
  próprio posto com HP e MP cheios. Abate gera a linha de chat
  `{abatedor} abateu Boneco.`; EXP segue 0.
- **Estado no cliente**: a cópia do spawner nasce antes da identidade chegar,
  então o registro re-envia vitais, flags, status, telégrafo e posição de
  cada boneco ao peer novo — sem isso, o espelho local ficaria na classe
  padrão até a primeira mudança.
- **Spawns**: todo servidor real nasce com os três bonecos. Sob `--autotest`
  os bonecos só nascem com a flag `--mobs`, então o `players_seen=2` e os
  cenários do marco 2 continuam intactos. No preview (`Ver o campo`) os
  bonecos existem localmente e o peão local resolve Golpe, as 30 habilidades,
  corrida, indicadores e cooldowns sozinho: o preview é o servidor de um
  peão só. A câmera do preview segue só o peão do jogador, nunca um boneco.
- **Cenário `mob`** (cliente único `black_mage`, servidor `--autotest
  --mobs`, orçamento 45 s): aproxima do acampamento oeste, abate o boneco
  sul de fora da visão com Fireball, confere a morte e o renascimento no
  posto após 5 s com 130 HP, então entra na visão/alcance do boneco central
  e apanha o contra-ataque telegrafado (`HP < 80`). Linha de passe:
  `selftest: mob kill=1 hitback=1 respawn=1`.
- **Clique**: clicar num slot da barra é idêntico a apertar a tecla dele.
  Habilidade ofensiva sem alvo travado não gasta nada e mostra a dica
  `Sem alvo travado (TAB)` no chat.

## Mira — addendum de 2026-12-03

Quarto override do dono, depois de jogar o campo. O TAB deixa de travar alvo.
A órbita do botão direito volta ao sinal horizontal anterior e fica invertida
só no vertical.

- Uma cruz acima do corpo, não no peão: a câmera olha para o personagem,
  então o centro da tela é o próprio jogador. O primeiro peão vivo cuja
  cápsula esse raio encontra, a ≤ 30 m e à frente da câmera, recebe o
  marcador: dourado se inimigo, azul se aliado. Inimigo furtivo não é marcado.
- Projétil (flecha ou bolt) com um inimigo na cruz, ou logo ao lado dela, parte
  em direção a esse inimigo e acerta. Sem ninguém, parte na horizontal para
  onde a câmera olha e pode errar. Gasta MP mesmo errando. Golpe continua o
  arco frontal do marco 2; se o inimigo da cruz já está nos 2,5 m, o corpo
  vira para ele antes do arco. Habilidade instantânea de inimigo e dash
  (Charge, Shadow Step) acertam quem está na cruz, dentro do alcance da
  habilidade; sem ninguém, não gastam nada. Cura e buff de aliado caem em
  quem está na cruz, se for aliado em alcance; senão, em si.
- O nome e a classe ficam acima da cabeça. A barra de vida fica acima do
  nome: o preto é o trilho, o vermelho encolhe dentro dele.
- Furtividade: você e os aliados veem o corpo a cerca de 35% de opacidade,
  com a tag de nome. Inimigos perdem malha, nome, barra e ponto no minimapa.
  No preview o espelho de estado passa a ser local, então a Camuflagem e o
  Hide aparecem no próprio corpo.
- O cenário `mob` não aperta TAB. O mago negro alinha em x ≈ −15, na linha
  do boneco oeste, e as duas Fireballs seguem em −Z.

## Flecha básica do Archer — addendum de 2026-12-03

Quinto override do dono no mesmo dia: o ataque básico a distância. Com um
inimigo marcado na cruz entre os 2,5 m do arco e os 20 m da flecha mais
longa, o Golpe do Archer vira uma flecha: os mesmos 25 de dano físico, a
mesma recarga de 0,8 s, sem MP, voando até o alvo marcado como qualquer
projétil. O passo de voo varre o segmento inteiro, então a flecha de
30 m/s não atravessa um corpo entre dois quadros; parede e plinto
derrubam; furtivo na cruz não é marcado. Dentro dos 2,5 m o arco frontal
continua valendo, e as outras cinco classes seguem só com o arco. A cruz
passa a medir os 30 m a partir do peão, não a partir da câmera. O cenário
`aim` fixa a regra por classe:
`selftest: aim class=<código> far=<0|1> near=1`.

## Combate e UX — addendum de 2026-12-03

Sexto override do dono: leitura de combate e sensação de impacto sem mudar
nenhuma constante nem cenário do marco 2.

- **Barra de habilidades**: slots de 64 px com número da tecla, nome e custo
  de MP, cores vivas quando prontas e escurecimento exclusivo durante a
  recarga. MP insuficiente pinta só o custo de vermelho; slots 7–0 vazios
  ficam em contorno suave; segurar a tecla ilumina o slot; passar o mouse
  mostra o cartão construído dos campos de `SkillData`.
- **Corrida no Shift**: livre (sem estamina), multiplica a velocidade por
  1,5× sobre slow e haste, viaja com `server_move(dir, sprint)` e toca
  `Running_A`. Cenário `sprint`: `selftest: sprint ok`.
- **Indicadores no chão**: segurar `2`–`6` desenha o alcance/área da
  habilidade (`AimShapes` + `AimIndicator`), soltar lança e `Esc` cancela;
  um toque rápido lança de imediato. Golpe (`1`/clique) segue instantâneo e
  pisca o setor frontal para todos; Explosive Arrow pulsa o raio de 3 m
  durante os 3 s de atraso.
- **Números flutuantes e quadro de alvo**: evento de acerto enviado só ao
  atacante e à vítima (`CombatText`): HP em vermelho (crítico maior em
  dourado), MP queimado/restaurado em azul, cura em verde, e palavras
  `Parry`, `Evade` e `Immune`. Um quadro abaixo do retrato mostra nome,
  classe, HP, MP e status do peão sob a cruz.
- **Status e impacto**: sincronização completa de status ativos com
  distintivos sobre a cabeça e pílulas cronometradas ao lado do retrato
  (furtividade inimiga continua oculta). Sensação de golpe com clipe de
  ataque, `Hit_A`, recuo apenas visual (posição do servidor não muda),
  tremor de câmera e pausa de animação de 70 ms nos dois peões.

## Paladino — adendo de 2026-12-05

O dono trocou o kit de cinco do Paladino pelo kit de seis acima. Warrior,
Assassin, Archer, White Mage e Black Mage continuam nas tabelas anteriores
até o passe de cada uma. Golpe, HP 100, MP 60, regeneração de 6 MP/s e os
cenários do marco 2 não mudam. `class-paladin` continua na linha de malha.
Não entra cenário novo em `tools/run-test.sh`.

Sanctum e Blade Storm custam 40 e 35 de MP: a barra de 60 não abre os dois
no mesmo instante. Aegis reduz o acerto direto e só então o escudo físico
absorve o que sobrou. O reflexo, quando escolhido, devolve 40% do dano de
antes desse corte. Blood Pact em 50% por 60 s é o pico pedido: um Golpe
conectado cura 13, e a outra metade da recarga de 120 s fica sem o efeito.

## Cinco classes — adendo de 2026-12-05

O dono trocou os kits de cinco de Warrior, Assassin, Archer, White Mage e
Black Mage pelos kits de seis acima. A tabela do Paladino de 2026-12-05
não se move. A frase daquele adendo que deixava as outras cinco para um
passe seguinte fica cumprida aqui. Golpe, os cinco pares de HP/MP, a
regeneração de 6 MP/s e os cenários do marco 2 não mudam. As linhas
`class-*` continuam as linhas de malha. Não entra cenário novo em
`tools/run-test.sh`.

Cegueira zera o acerto direto de quem está cego. Sono é um atordoamento
que qualquer dano limpa. Miniatura zera o acerto direto desse alvo contra
o conjurador e acaba quando o alvo recebe dano. A poça da Black Rain fica
num ponto fixo; o tick da Blade Storm continua seguindo o Paladino.
Sanctuary cura HP e MP de aliados no pulso. A armadilha é uma por
arqueiro. Os ecos somam metade do acerto do dono e morrem em um golpe
inimigo, sem virar peão de jogador. Predator é a única furtividade que
um ataque não quebra, e só abaixo do teto de velocidade.

## Alvo travado — adendo de 2026-12-08

O dono trocou a mira da cruz pelo alvo travado. Este adendo ganha do
adendo de mira de 2026-12-03 para quem joga no teclado.

- O clique esquerdo num peão vivo trava esse peão. Aliado e inimigo travam.
  Inimigo furtivo não trava. O clique no chão vazio, ou Esc, solta. Morto
  ou furtivo solta sozinho.
- Tab trava o inimigo vivo, não furtivo, mais próximo que está na tela e a
  até 30 m. O Tab seguinte pega o próximo nessa ordem e volta ao primeiro.
  Shift+Tab faz o mesmo com aliados vivos.
- Segurar o botão direito no mundo gira a câmera. A roda aproxima. O
  movimento segue a câmera.
- O Golpe continua a tecla 1 e o primeiro atalho. Um botão Auto nesse
  atalho, ligado, repete o Golpe no inimigo travado quando a recarga de
  0,8 s acabou e o alvo está no alcance: arco a até 2,5 m, ou a flecha
  básica do arqueiro entre 2,5 m e 20 m. Fora do alcance o Auto espera e
  não gasta a recarga. O botão fica ligado ao trocar de alvo e fica quieto
  enquanto o peão está morto.
- Duplo clique esquerdo num inimigo liga o Auto. Com um inimigo já
  travado, a tecla ou o clique do Golpe também liga o Auto. Com Auto
  ligado e sem tecla de movimento, o peão anda até o inimigo: para a
  cerca de 1,9 m no corpo a corpo, ou quando a flecha básica já alcança,
  dentro de 20 m. Uma tecla de movimento ganha da caminhada enquanto está
  presa. O corpo vira suave, cerca de 10 rad/s, para o inimigo travado o
  tempo todo, mesmo parado ou andando de lado. Sem inimigo travado, a
  caminhada continua virando para a direção do passo.
- Uma habilidade pronta que precisa de alcance anda até cerca de 0,6 m
  dentro do próprio alcance, acerta o alvo travado uma vez e para.
  Habilidade em si mesma solta no lugar. A tecla de movimento ganha
  enquanto está presa, e outra tecla troca a habilidade da caminhada.
- O clique direito num atalho usa a habilidade, como a tecla. Segurar o
  direito e passar pelos atalhos usa cada um uma vez. O clique esquerdo
  no atalho continua usando.
- Habilidade de chão (salto, poça, explosão) cai nos pés do inimigo
  travado quando ele está no alcance. Sem alvo, a tecla ou o clique
  direito arma o anel e o próximo clique esquerdo no chão solta.
- Sem alvo válido, habilidade ofensiva não gasta nada e o chat mostra
  `Sem alvo travado (TAB)`.
- A cruz some. O alvo travado ganha a marca sobre a cabeça, um anel no
  chão (dourado no inimigo, azul no aliado) e o quadro com a faixa da
  nação e um controle para soltar. Um anel mais fraco segue o peão sob
  o cursor.
- Os cenários headless (`--scenario=`) continuam marcando pelo raio à
  frente quando não há alvo travado, para que `combat`, `aim` e `mob`
  sigam nas linhas de sempre. O jogador no teclado não tem esse recurso.

## Alcance corpo a corpo — adendo de 2026-12-12

O dono manteve os seis ofícios de cada classe e mudou só estes números.
HP, MP, Golpe e os custos de MP ficam. Aegis, Blood Pact e Sanctum ficam
na linha de 2026-12-05.

- Hook puxa para 1,6 m, alcance 12 m, evolução de alcance 16 m. Root 6 s,
  dano 0.
- Still Field silencia por 4 s. A evolução de silêncio passa a 6 s. Dano
  22 e raio 4 m ficam.
- Blade Storm fica com raio 4 m. A evolução de área passa a 6 m. O tick
  de 5 e os 30 s ficam.
- Charge e Shadow Blink passam a 12 m, com evolução de alcance 16 m.
  Crushing Leap pousa até 12 m. O raio e o dano do salto ficam.
- Arqueiro, White Mage e Black Mage não entram neste passe.

## Imunidade do Guerreiro — adendo de 2026-12-12

O dono manteve Charge, War Stomp, Crushing Leap, Second Wind e Keen Edge, e
trocou Crescent Cut por Unbreakable. HP, MP, Golpe e os custos de MP ficam.

- Charge para a 1,6 m do alvo. Alcance 12 m e stun 3 s ficam.
- War Stomp causa 25 e abre 5 m. A evolução de área passa a 7 m.
- Crushing Leap abre 5 m. A evolução de área passa a 7 m. O dano 35 e o
  alcance 12 m ficam.
- Unbreakable, na tecla 7, limpa os debuffs de quem conjura e dos peões
  vivos da mesma nação a até 6 m, e os deixa imunes a novos debuffs e a
  puxões por 10 s. Quem sair do círculo mantém o efeito. Dano direto
  continua acertando. Evolução: raio 8 m ou 15 s.

## Pó do Assassino — adendo de 2026-12-12

O dono manteve os seis ofícios. HP, MP, Golpe e os custos de MP ficam.
Shadow Blink, Vanish, Killer Instinct, Adrenaline e Shadow Clones ficam
na linha de 2026-12-05, com o alcance de 12 m do adendo de corpo a corpo.

- Blinding Powder cega por 5 s em 5 m e recua 6 m. A evolução de área
  passa a 7 m. A evolução de cegueira fica em 8 s.

## Arco do Arqueiro — adendo de 2026-12-12

O dono manteve os seis ofícios. HP, MP, Golpe, a flecha básica de 20 m e
os custos de MP ficam. Arrow Rain fica em 28, raio 4 m e alcance 16 m.

- Pinning Shot voa 20 m. O dano 12 e o stun 3 s ficam. Não há ramo de
  alcance: stun 5 s e o impacto em 3 m ficam.
- Backstep Volley abre 5 m e recua 6 m. O dano 24 fica. Veneno e slow ficam.
- Fade quebra ao receber dano e também no Golpe ou na habilidade. O crítico
  e o stun de 2 s viajam só nesse acerto do arqueiro. Os 20 s ficam.
- Explosive Trap causa 55 em 5 m. Os 120 s armados, o custo e os ramos
  de veneno e slow ficam. Um conjuro novo substitui a armadilha anterior.
- Predator dura 8 s e deixa andar a 3,2 m/s sem quebrar. O ramo de duração
  fica em 16 s. O ramo de andar passa a 4,8 m/s. Atacar não quebra.

## Chuva do White Mage — adendo de 2026-12-12

O dono manteve os seis ofícios. HP, MP, Golpe, o bolt mágico de 20 m e
os custos de MP ficam. Cure fica em 40 a 14 m. Zeal e Sanctuary ficam.

- White Rain alcança 16 m e abre 4 m. O dano 32 fica. O ramo de área
  passa a 6 m. O stun de 2 s fica.
- Bastion e Cleanse alcançam 14 m, o mesmo alcance de Cure. O escudo de
  50 por 60 s fica, e Cleanse continua tirando o primeiro efeito, stun
  incluído. Não há ramo de alcance.

## Alcance do Black Mage — adendo de 2026-12-12

O dono manteve os seis ofícios. HP, MP, Golpe, o bolt mágico de 20 m e
os custos de MP ficam. Mana Shield, Slumber Mist, Dark Bolt e Meteor ficam.

- Shrink alcança 16 m, o mesmo alcance de Dark Bolt e Meteor. O slow de
  40%, a metade do tamanho, os 6 s e o acerto zerado ficam. Os ramos de
  9 s e de 4 m ficam. Não há ramo de alcance.
- Black Rain alcança 16 m e continua uma poça de 4 m no ponto do alvo,
  6 mágico por segundo por 10 s. Os ramos de slow e de 10 por tick ficam.
  Não há ramo de alcance.

## Alcance do boneco — adendo de 2026-12-12

O boneco da torre só conjura uma habilidade dentro do alcance dessa
habilidade: Charge e Crushing Leap a 12 m, Arrow Rain, Meteor e Dark Bolt a
16 m. Nenhum número de kit muda.

## Fora do escopo do milestone 3

- Malhas, animações e VFX novos de artistas; sons.
- Undead: o bônus contra mortos-vivos sai das tabelas (decisão do dono).
- Ajuste de qualquer constante do marco 2. Mudar um número é outro marco.
- Hierarquia de honra, EXP acima de 0, nível acima de 1, economia.
- Mundo aberto, outra arena, PvE, quests, inventário, equipamento.
- Compensação de lag, rewind, detecção de furtividade por proximidade.

## English summary

Milestone 3 adds the six classes and all 30 skills to the same Nation War
arena. M2 constants, Golpe, and scenarios stay byte-identical; Paladin keeps
100 HP so the M2 rules hold exactly. Every class picks HP/MP from a fixed
table (100/60, 130/50, 95/70, 90/70, 80/130, 80/150), MP regenerates 6/s,
and every living pawn regains 1% of its max HP every 3 s even while hit.
Every skill costs MP with the cooldowns from the brief. Damage and heal
ranges are uniform integer server rolls. A hard target system (TAB enemies,
Shift+TAB allies, 30 m) drives unit-targeted skills; heals fall back to
self. Arrows fly 30 m/s and magic 20 m/s, blocked by walls and the plinth.
CC rules are simple: same type refreshes, different types coexist, polymorph
breaks on damage, stun blocks move and skills, root blocks move only, no
diminishing returns. Provoke makes nearby enemies deal −30% to anyone but
the paladin; Parry/Sidestep negate the next direct hit inside a 5 s window;
stealth hides mesh, tag, and minimap dot from enemies but blocks nothing.
The five classes without meshes use the KayKit knight with weapon variants
and stay `mesh=pending`. Six new `class-*` headless scenarios use the exact
pass lines from classes.md; per-skill unit tests lock every number above.

The 2026-12-03 jump addendum adds Space-jump by a second owner override:
gravity 9.8, impulse 4.5 (1.033 m peak, 0.918 s airtime), one extra air jump
per takeoff, total air control, phases and CC like movement, no combat
effect (hit tests stay XZ-only), and the `jump` scenario proving the double
jump with `selftest: jump double_ok=1 landed_ok=1`.

The 2026-12-03 mobs addendum adds training dummies by a third owner
override (PvE was out of scope): three warrior-look `Boneco` pawns posted
near the Rocket wall, faction `mob`, Golpe-only fight-back within 2.5 m,
player death/respawn rules at their own post, present on every real server
and locally in the solo preview (which now resolves the full kit, keys and
clicks alike). Clicking a slot casts exactly like its key; offensive skills
without a locked target show the "Sem alvo travado (TAB)" hint. The `mob`
scenario locks spawn, ranged kill, respawn and the counterattack with
`selftest: mob kill=1 hitback=1 respawn=1`.

The 2026-12-03 aim addendum replaces TAB lock with a crosshair above the body:
a shot with an enemy under the crosshair, or just beside it, flies at that
enemy; with nobody there it flies along the camera's horizontal look and can
miss. Golpe stays the frontal arc and turns to face that enemy when they are
already inside 2.5 m. Dashes need the enemy under the crosshair, heals land
on that ally or on you, right-click orbit is inverted on pitch only, and
stealth is a 35% ghost for you and your allies while enemies see nothing.
Names sit above the head, and the red health fill shrinks inside the black bar.
The same-day basic-arrow addendum turns the archer's Golpe against a marked
enemy between 2.5 m and 20 m into a flying arrow — the same 25 physical, the
same 0.8 s, no MP — keeps the frontal arc inside melee reach and every other
class melee-only, measures the 30 m crosshair window from the pawn instead of
the camera, sweeps each flight step so no body is skipped, and locks the
rule per class with the `aim` scenario (`selftest: aim class=<code>
far=<0|1> near=1`).

The 2026-12-03 battle-UX addendum upgrades combat readability without
touching M2 constants: 64 px skill slots (bright when ready, dark only on
cooldown, key badge, MP cost, hover card), free 1.5x Shift sprint (`sprint`
scenario), hold-to-aim ground indicators on keys 2-6 with Golpe arc flashes
and Explosive Arrow blast circles, floating HP/MP combat text delivered only
to attacker and victim, a target frame under the portrait, full status
badges/timers, visual-only recoil with hit-pause and camera shake, and a
west-camp mob AI (`MobAI`) that wanders, chases on 10 m sight or ranged hit,
telegraphs a dodgeable 0.6 s red sector before swinging, and leashes at 20 m.

The 2026-12-03 battle-UX addendum upgrades combat readability without
touching M2 constants: 64 px skill slots (bright when ready, dark only on
cooldown, key badge, MP cost, hover card), free 1.5x Shift sprint (`sprint`
scenario), hold-to-aim ground indicators on keys 2-6 with Golpe arc flashes
and Explosive Arrow blast circles, floating HP/MP combat text delivered only
to attacker and victim, a target frame under the portrait, full status
badges/timers, visual-only recoil with hit-pause and camera shake, and a
west-camp mob AI (`MobAI`) that wanders, chases on 10 m sight or ranged hit,
telegraphs a dodgeable 0.6 s red sector before swinging, and leashes at 20 m.

The 2026-12-05 Paladin addendum replaces that class's five skills with six:
Hook, Aegis, Blood Pact, Still Field, Sanctum and Blade Storm, on keys 2–7.
Durations and cooldowns are the owner's figures; damage, MP, range and
radius are filled against 100 HP and 60 MP. One evolution branch per skill
is chosen on the class menu and locked for the connection; no pick ships
the base line. The other five kits stay as they are. Golpe, the Paladin
pool, MP regen and the milestone-2 scenarios stay. Root is the immobilize,
silence blocks skills only, one enemy cast spends one Sanctum charge, and
a Blade Storm tick does not.

The same day's five-class addendum replaces Warrior, Assassin, Archer,
White Mage and Black Mage the same way. Durations and cooldowns stay the
owner's figures, including Keen Edge at 600 s, Killer Instinct at 120 s,
Zeal at 300 s, Mana Shield at 120 s and Second Wind at 60 s. Damage, MP,
range and radius are filled against each class pool. Paladin's table does
not move. Blind zeroes the blinded pawn's direct hits. Sleep is a stun
that any damage clears. Shrink zeroes that target's direct hits against
the caster and ends when the target takes damage. Black Rain stays on a
fixed point. Sanctuary pulses HP and MP to allies. One trap per archer.
Clone echoes add half of the owner's hit and die to one enemy hit without
becoming players. Predator is the only stealth an attack does not break,
and only under its speed cap.

The 2026-12-08 hard-lock addendum replaces the crosshair for the keyboard
player. Left click locks a living pawn, empty ground or Esc clears it, and
a dead or stealthed lock drops. Tab locks the closest on-screen enemy
within 30 m and then the next by distance; Shift+Tab does the same for
allies. Right-hold still orbits. Golpe stays key 1, and an Auto toggle on
that slot repeats it at the locked enemy only while the 0.8 s cooldown is
ready and the lock is inside the melee arc or, for an archer, the basic
arrow. A double left click on an enemy turns Auto on. With an enemy already
locked, the Golpe key or slot click also turns Auto on. While Auto is on
and no movement key is held, the pawn walks in: melee stops near 1.9 m,
and an archer stops once the basic arrow can fly, inside 20 m. A held
movement key wins for that moment. The body turns smoothly, about 10 rad/s,
toward the locked enemy the whole time, standing or strafing. With no
enemy lock, walking still faces the travel direction. A ready skill that
needs range walks to about 0.6 m inside its own range, hits that lock
once, and stops. A self skill casts in place. A held movement key wins,
and another number replaces the skill being walked toward. Right click uses a
shortcut, and holding right while sliding the
bar uses each slot once. A ground skill drops at the locked enemy's feet
when that lock is in range; otherwise the ring stays up until a left click
on the ground. An offensive skill with no valid lock spends nothing and
the chat shows `Sem alvo travado (TAB)`. The plus is gone; the lock keeps
the overhead mark, a feet ring, and the target plate. Headless `--scenario=`
rows still mark with the forward ray when nothing is locked, so `combat`,
`aim`, and `mob` keep their pass lines.

The 2026-12-12 melee-reach addendum keeps every skill's job. Hook lands
the enemy at 1.6 m from 12 m (reach evolution 16 m), root 6 s, no damage.
Still Field silences for 4 s (silence evolution 6 s). Blade Storm's radius
is 4 m (area evolution 6 m); the 5-damage tick and 30 s stay. Charge and
Shadow Blink reach 12 m (reach evolution 16 m). Crushing Leap lands out to
12 m. Archer, White Mage, and Black Mage ranges stay. HP, MP, Golpe, and
MP costs stay.

The 2026-12-12 Warrior addendum keeps Charge, War Stomp, Crushing Leap,
Second Wind, and Keen Edge, and replaces Crescent Cut with Unbreakable.
Charge stops 1.6 m from the target. War Stomp deals 25 in a 5 m radius
(area evolution 7 m). Crushing Leap lands in a 5 m radius (area evolution
7 m). Unbreakable cleanses the caster and living same-nation pawns within
6 m, then blocks new debuffs and pulls for 10 s (radius evolution 8 m, or
15 s). They keep it if they walk away. Direct hits still deal damage. HP,
MP, Golpe, and MP costs stay.

The 2026-12-12 Assassin addendum keeps all six jobs. Blinding Powder
blinds for 5 s in a 5 m radius and steps back 6 m (area evolution 7 m,
blind evolution 8 s). Shadow Blink, Vanish, Killer Instinct, Adrenaline,
and Shadow Clones stay. HP, MP, Golpe, and MP costs stay.

The 2026-12-12 Archer addendum keeps all six jobs. Pinning Shot reaches
20 m. Backstep Volley is a 5 m circle and a 6 m step. Fade breaks on
damage and on the archer's own Golpe or skill; the crit and the 2 s stun
ride only on that action. Explosive Trap deals 55 in 5 m. Predator lasts
8 s and walks at 3.2 m/s without breaking (walk evolution 4.8 m/s, duration
evolution 16 s). An attack still does not break it. Arrow Rain stays.
HP, MP, Golpe, the 20 m basic arrow, and MP costs stay.

The 2026-12-12 White Mage addendum keeps all six jobs. White Rain reaches
16 m in a 4 m circle (area evolution 6 m). Damage stays 32, and the stun
branch stays 2 s. Bastion and Cleanse reach 14 m, the same reach as Cure.
Bastion still absorbs 50 for 60 s. Cleanse still removes the first debuff,
and stun still counts. Cure, Zeal, and Sanctuary stay. HP, MP, Golpe, the
20 m magic bolt, and MP costs stay.

The 2026-12-12 Black Mage addendum keeps all six jobs. Shrink and Black
Rain reach 16 m, the same reach as Dark Bolt and Meteor. Shrink still
slows 40%, halves size for 6 s, and zeroes that target's hits. Black Rain
stays a 4 m puddle, 6 magic each second for 10 s, where the target stood.
Mana Shield, Slumber Mist, Dark Bolt, and Meteor stay. HP, MP, Golpe, the
20 m magic bolt, and MP costs stay.

The 2026-12-12 dummy addendum keeps every kit number. The tower dummy casts
a skill only inside that skill's own reach: Charge and Crushing Leap at
12 m, Arrow Rain, Meteor, and Dark Bolt at 16 m.
