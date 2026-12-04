# Visão do jogo

Este arquivo é a única imagem do jogo. Se um brief, um chat ou outro doc
discordar daqui, este arquivo ganha. Não invente nação, cor ou classe.

Os códigos internos `aethor`, `drakhar` e `uni` são ids do código e dos
logs. Não são os nomes que o jogador lê. O placar de duas pontas do marco 2
continua usando `aethor` e `drakhar`; isso não muda os nomes.

## Nações

| Nome | Cor | Código | Spawn no campo atual |
| --- | --- | --- | --- |
| Rocket | laranja `(0,95, 0,48, 0,12)` | `drakhar` | `(0, 1,5, -38)` |
| Arbone | azul `(0,25, 0,5, 1)` | `aethor` | `(0, 1,5, 38)` |
| Uni | rosa `(0,96, 0,45, 0,7)` | `uni` | `(38, 1,5, 0)` |

São três nações fixas. O menu, o placar e a tag mostram Rocket, Arbone e Uni.

## O que já está decidido

- Campo pequeno com muros de pedra, torres e a Relíquia Central no meio.
- Paladino com espada de uma mão e escudo. A cor da nação fica no escudo e na tag.
- Combate de ação em terceira pessoa. O botão esquerdo do mouse gira a câmera em volta do personagem inteiro, o botão direito dá o Golpe, a roda aproxima, e o movimento segue a câmera. O ciclo de guerra e a relíquia decidem a rodada.
- Seis classes iniciais: Assassin, Archer, Warrior, Paladin, White Mage, Black Mage. Silhuetas, cenários e malhas em [`classes.md`](classes.md). Todas as seis têm malha própria hoje.
- Hierarquia de honra: o nome está decidido; os degraus não.
- Economia SLETH/LETH: o nome está decidido; nenhum valor, contrato ou divisão de receita entra num brief. Nodes recebem só pontos.

## English

Three fixed nations: Rocket (orange, code `drakhar`), Arbone (blue, code `aethor`), Uni (pink, code `uni`). The left mouse button orbits the camera around the whole character, the right button is the basic strike, the wheel zooms, and movement follows the camera. Class silhouettes, scenarios and meshes are in [`classes.md`](classes.md); all six classes have their own meshes today. This file wins over every other brief. Do not invent nations, colors, class names, token amounts, or revenue shares. Node briefs promise points only.
