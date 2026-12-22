# Visão do jogo

Este arquivo é a única imagem do jogo. Se um brief, um chat ou outro doc
discordar daqui, este arquivo ganha. Não invente facção, cor ou classe.

O título público é **Dungeons and Wars**, publicado pela LiberEther.

Ambientação canônica: **-1500 Netheriel** — um século após a Libertação dos
Gnomos, uma cidade arcana flutuante erguida sobre picos invertidos e sustentada
por **Mythallars** que canalizam a Trama de Ether. Suas armas são mágicas
(quasimágicas), energizadas pela aura dos Mythallars em todas as seis classes.
Três facções humanas (abertas a qualquer classe) disputam o **Mythallar
Primordial** (Relíquia Central) em **Castelo Magnolia** na Guerra de Facções e
desafiam a antiga **Torre Infinita** de obsidiana, anterior aos próprios
Mythallars, além da borda da cidade.

Os códigos internos `aethor`, `drakhar` e `uni` são ids do código e dos
logs. Não são os nomes que o jogador lê. O placar de duas pontas do marco 2
continua usando `aethor` e `drakhar`; isso não muda os nomes.

## Facções

| Nome | Cor | Código | Spawn no campo atual |
| --- | --- | --- | --- |
| Rocket | laranja `(0,95, 0,48, 0,12)` | `drakhar` | `(0, 1,5, -38)` |
| Arbone | azul `(0,25, 0,5, 1)` | `aethor` | `(0, 1,5, 38)` |
| Uni | rosa `(0,96, 0,45, 0,7)` | `uni` | `(38, 1,5, 0)` |

São três facções fixas. O menu, o placar e a tag mostram Rocket, Arbone e Uni.

## O que já está decidido

- **Castelo Magnolia** (ilha-fortaleza das Três Pontes) é onde acontece a Guerra de Facções, com muros de pedra, torres e a Relíquia Central no meio.
- Paladino com espada de uma mão e escudo. A cor da facção fica no escudo e na tag.
- Combate com alvo travado. O clique esquerdo num peão trava esse alvo; o clique no chão vazio solta e o peão anda até esse ponto; Esc solta. Uma tecla de movimento cancela essa caminhada. Tab escolhe o inimigo vivo mais próximo na tela, a até 30 m, e o próximo Tab passa ao seguinte; Shift+Tab faz o mesmo com aliados. Segurar o botão direito gira a câmera, a roda aproxima, e o movimento segue a câmera. O Golpe é a tecla 1 e o botão Auto no primeiro atalho. Um duplo clique esquerdo num inimigo liga o Auto. Com um inimigo já travado, a tecla ou o clique do Golpe também liga o Auto. Com Auto ligado e nenhuma tecla de movimento, o peão anda até o inimigo travado e o Golpe repete quando ele está no alcance. Uma habilidade pronta que precisa de alcance anda até dentro do próprio alcance, acerta esse alvo uma vez e para. O corpo vira suave para esse inimigo o tempo todo. O clique direito num atalho usa a habilidade, e segurar o direito passando pelos atalhos usa cada um. O ciclo de guerra e a relíquia decidem a rodada.
- Seis classes iniciais: Assassin, Archer, Warrior, Paladin, White Mage, Black Mage. Silhuetas, cenários e malhas em [`classes.md`](classes.md). Todas as seis têm malha própria hoje.
- Hierarquia de honra: o nome está decidido; os degraus não.
- Economia SLETH/LETH: o nome está decidido; nenhum valor, contrato ou divisão de receita entra num brief. Nodes recebem só pontos.
- Exceção do dono, 2026-12-12: [`economy.md`](economy.md) fixa as regras de nível, Torre, missão diária, refino e SLETH simulado. O jogo só roda um contador SLETH dentro do jogo: sem blockchain, sem contrato, sem dinheiro real. Os briefs dos nodes continuam só com pontos.

## English

The public title is **Dungeons and Wars**, published by LiberEther.

Canonical setting: **-1500 Netheriel** — a century after the Freedom of the Gnomes, a grand floating arcane city sustained by blazing **Mythallars** tapping the **Ether-Weave**, whose aura charges the quasimagical weapons of all six classes. Three fixed human factions (open to every class) clash for the **Prime Mythallar** (Central Relic) inside **Castle Magnolia** and ascend the pre-Mythallar obsidian **Infinity Tower** beyond the city's rim. Three fixed factions: Rocket (orange, code `drakhar`), Arbone (blue, code `aethor`), Uni (pink, code `uni`). Left click locks a pawn. Empty ground clears the lock and walks the pawn to that point; a movement key cancels the walk. Esc clears the lock. Tab locks the closest enemy on screen within 30 m (Shift+Tab locks an ally). Hold the right button to orbit the camera, the wheel zooms, and movement follows the camera. Golpe is key 1 and the Auto toggle on the first slot. A double left click on an enemy turns Auto on. With an enemy already locked, the Golpe key or slot click also turns Auto on. While Auto is on and no movement key is held, the pawn walks to the locked enemy and Golpe repeats once that enemy is in reach. A ready skill that needs range walks to just inside its own range, hits that lock once, and stops. The body keeps turning smoothly toward that enemy. Right click uses a shortcut, and holding right while sliding across the bar uses each one. Class silhouettes, scenarios and meshes are in [`classes.md`](classes.md); all six classes have their own meshes today. This file wins over every other brief. Do not invent factions, colors, class names, token amounts, or revenue shares. Node briefs promise points only.
