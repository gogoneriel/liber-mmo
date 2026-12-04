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
| Alvo de TAB | peões inimigos vivos e não furtivos a ≤ 30 m, ordem crescente de peer id, laço infinito |
| Alvo de Shift+TAB | peões aliados vivos a ≤ 30 m, mesma ordem, laço infinito |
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

Slot 1 é o Golpe para toda classe. Habilidades ocupam os slots 2 a 6, teclas
2 a 6, na ordem da tabela. Nomes de classe na interface: Assassin, Archer,
Warrior, Paladin, White Mage, Black Mage.

### Paladin — `paladin`

| Slot | Habilidade | Efeito | MP | Alvo | Recarga |
| --- | --- | --- | --- | --- | --- |
| 2 | Shield Bash | 40–60 físico + stun 3,0 s | 25 | enemy 3 m | 12 s |
| 3 | Remedy | cura 120–180 | 35 | ally 12 m | 8 s |
| 4 | Nemesis | 50–70 físico + slow 40% por 6 s | 28 | enemy 3 m | 6 s |
| 5 | Provoke | inimigos a 5 m do paladino: −30% de dano a quem não for ele, por 4 s | 20 | self (raio 5) | 12 s |
| 6 | Guardian | −30% de dano recebido por 10 s | 40 | self | 30 s |

### Warrior — `warrior`

| Slot | Habilidade | Efeito | MP | Alvo | Recarga |
| --- | --- | --- | --- | --- | --- |
| 2 | Parry | anula o próximo acerto direto em 5,0 s | 10 | self | 12 s |
| 3 | Revitalize | cura `round(1,5% HP máx)` por tick de 1,0 s, por 45 s | 15 | self | 120 s |
| 4 | Slash | 55–80 físico | 18 | enemy 3,5 m | 6 s |
| 5 | Charge | avanço de até 8 m até 2,0 m do alvo + 40–60 físico + stun 3,0 s | 30 | enemy 8 m | 20 s |
| 6 | Armor Break | 50–70 físico + vulnerability +25% físico por 12 s | 30 | enemy 3,5 m | 12 s |

### Assassin — `assassin`

| Slot | Habilidade | Efeito | MP | Alvo | Recarga |
| --- | --- | --- | --- | --- | --- |
| 2 | Sidestep | anula o próximo acerto direto em 5,0 s | 12 | self | 15 s |
| 3 | Shadow Step | teleporta a 1,2 m atrás do alvo (≤ 6 m) + 50–70 físico | 25 | enemy 6 m | 12 s |
| 4 | Venom Strike | 40–60 físico + veneno 25/s por 6 s + root 2,5 s | 28 | enemy 2,5 m | 10 s |
| 5 | Quickstep | +25% velocidade e 15% esquiva por 10 s | 20 | self | 25 s |
| 6 | Hide | furtividade 15 s; quebra ao usar habilidade ou ao receber dano | 30 | self | 30 s |

### Archer — `archer`

| Slot | Habilidade | Efeito | MP | Alvo | Recarga |
| --- | --- | --- | --- | --- | --- |
| 2 | Dispel Shot | remove o buff benéfico mais recente do alvo | 15 | enemy 20 m (flecha) | 12 s |
| 3 | Explosive Arrow | 35–50 físico no impacto; 70–100 físico a 3 m do ponto de impacto 3,0 s depois, raio 3 m, inimigos | 30 | enemy 18 m (flecha) | 6 s |
| 4 | Weakening Shot | 45–65 físico + vulnerability +20% físico por 15 s | 25 | enemy 20 m (flecha) | 8 s |
| 5 | Leg Shot | 40–60 físico + slow 40% por 6 s | 22 | enemy 18 m (flecha) | 10 s |
| 6 | Camouflage | furtividade 20 s; quebra ao usar habilidade | 35 | self | 40 s |

### White Mage — `white_mage`

| Slot | Habilidade | Efeito | MP | Alvo | Recarga |
| --- | --- | --- | --- | --- | --- |
| 2 | Holy Bolt | 60–85 mágico (projétil 20 m/s) | 22 | enemy 15 m (projétil) | 2 s |
| 3 | Cure | cura 150–220 | 40 | ally 14 m | 4 s |
| 4 | Magic Shield | absorve até 250 de dano físico por 10 s | 45 | ally 12 m | 20 s |
| 5 | Bless | +15% de dano físico e mágico por 300 s | 35 | ally 12 m | 10 s |
| 6 | Regeneration | cura 30 a cada 2,0 s por 10 s (5 ticks) | 30 | ally 12 m | 15 s |

### Black Mage — `black_mage`

| Slot | Habilidade | Efeito | MP | Alvo | Recarga |
| --- | --- | --- | --- | --- | --- |
| 2 | Mana Draw | recupera sorteio uniforme de 50% a 100% do MP máx | 10 | self | 120 s |
| 3 | Fireball | 70–95 mágico + queimadura 20/s por 6 s; crítico 25% de chance, ×1,5 no dano | 28 | enemy 16 m (projétil) | 4 s |
| 4 | Polymorph | alvo vira bicho por 15 s; quebra ao receber dano | 50 | enemy 14 m (projétil) | 40 s |
| 5 | Shockwave | 55–75 mágico + slow 35% por 6 s | 25 | enemy 15 m (projétil) | 8 s |
| 6 | Mana Shield | 40% do dano recebido vira perda de MP por 12 s | 40 | self | 25 s |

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
- Slots 2–6: nome da habilidade da classe, tecla visível, borda dourada
  pronta, faixa preta alfa 0,55 `restante / recarga` de baixo para cima só
  depois do aceite do servidor. Slots 7–0 seguem inativos.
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
and every skill costs MP with the cooldowns from the brief. Damage and heal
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
