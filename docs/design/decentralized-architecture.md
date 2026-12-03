# Arquitetura do MMO descentralizado

Como chegamos ao jogo da imagem-alvo (MMO 3D, guerra de nações, relíquia
central, HUD completa) **sem ninguém pagar VPS cara nem conta de modelo em
escala**: a rede de nodes LiberEther constrói, e mais para frente hospeda.

Este documento é o plano de longo prazo ao lado do
[`milestone-1.md`](milestone-1.md), que já é a fatia em miniatura.

## Visão

O alvo final é o estilo da prévia: um MMORPG 3D desktop com as três nações
de [`vision.md`](vision.md) (Rocket, Arbone e Uni), guerra de nações com placar, captura
da Relíquia Central, chat com abas, minimapa, barra de habilidades. O jogo é
construído por agentes de IA sobre esta arquitetura:

```
Cursor + Grok bots (API, pouco)     Nodes LiberEther (local, de graça)      Hostinger (Pain, barato)
-------------------------------     -----------------------------------    -----------------------
Jiraya → design dos sistemas        modelo local gera código GDScript       Pain orquestra a fila
Itachi → código difícil            gera assets/dados do jogo (futuro)       Konan revisa (API, só review)
Konan → review final               bot headless JOGA o jogo (futuro)         abre PR, merge no teste verde
Lelouch → arte/direção             futuramente HOSPEDA o servidor (fase 2)
```

A regra de custo: **geração em massa = energia dos nodes; API = só a ponte
fina de review** (Konan e o Pain). Cursor, os bots e o Pain continuam
podendo usar API — a diferença é que o volume sai da rede.

## Os três caminhos de operador

Todo operador escolhe **onde a IA roda**; os pontos são **os mesmos** nos
três caminhos, porque a unidade computacional é fixa por tipo de tarefa.
Quem paga a computação é sempre o operador:

| Caminho | O que roda onde | Quem paga |
| --- | --- | --- |
| **Local** (padrão, um comando) | Modelos na máquina do operador: Ollama (texto e código do jogo), Speaches (voz), LocalAI (imagem) | Só energia e barulho |
| **API própria** (para PC fraco) | A chave de API do próprio operador paga o provedor (GLM ou qualquer endpoint compatível com a OpenAI) | A conta de API é dele |
| **VPS** (para 24/7) | O operador aluga a VPS e roda o node nela, com modelo local ou chave de API dentro | O aluguel da VPS é dele |

O instalador mede a máquina (núcleos, RAM, GPU, disco) e **só anuncia os
tipos de tarefa que passaram no teste** — texto, código do jogo, voz,
imagem. O resultado aparece no terminal e no painel Nodes. Nada de forçar
uma máquina fraca a pegar trabalho que ela não aguenta.

Comando único (Ubuntu, VPS ou Windows com WSL):

```bash
curl -fsSL https://wallet.liberether.com/install | bash
```

## Pontos = futura receita

O ledger de pontos de node — dias online + unidades de computação por
tarefa concluída — é **a mesma contabilidade** que vai dividir os 50% da
receita dos jogos LiberEther entre os operadores (os outros 50% compram e
queimam LETH). Pontos ganhos hoje já contam: o que o operador acumular é o
placar usado na divisão quando os jogos lançarem. Nada aqui paga dólares
hoje, e nada promete rendimento.

## Fase 1 — construir (o liber-mmo evolui até a imagem)

- **Base:** este repositório (Godot 4.6, gates determinísticos, ciclo do
  Pain) continua sendo o jogo. Nada de repo novo.
- **Nodes geram:** com o modelo local (Ollama; o de código é escolhido pela
  VRAM/RAM), cada node pega jobs `game-code` — e depois novos kinds:
  `game-asset` (props low-poly, dados de itens), `game-test` (um bot headless
  entra no servidor, anda, ataca, captura a relíquia; merge só com o teste
  verde, além dos gates de código que já existem).
- **Review:** Konan/Pain usam API **só para revisar** o que os nodes
  produziram. O caro era a geração em massa; com ela na rede, a API vira
  uma fração.
- **Tarefa recusada:** um resultado ruim não estraga nada — a tarefa volta
  à fila para o próximo node, até 3 tentativas, e o node que falhou é
  pulado na próxima disputa.
- **Slice:** a guerra de nações em miniatura do milestone 1 cresce até o
  loop completo — combate, captura com regras reais, placar que decide.
  É o coração da imagem e é o que os bots conseguem testar sozinhos.
- **Gráficos:** estilizado/low-poly com packs CC0 primeiro (roda em
  qualquer PC e nos nodes de teste). O visual da imagem é um upgrade de
  assets por cima da mesma arquitetura, quando o pipeline de arte existir.
- **Plataforma:** desktop primeiro (Windows e Linux, que já exportam).

## Fase 2 — hospedar (quando a rede aguentar)

- Novo job kind `game-host`: um node estável 24/7 roda o servidor
  multiplayer autoritativo deste projeto como mais um container, igual ao
  worker atual.
- Pago na **mesma moeda**: pontos por unidade de computação, uma
  contabilidade só, e depois a mesma divisão dos 50% da receita. Sem duas
  classes de operador.
- O mundo online nasce descentralizado: cada servidor de node é um campo
  de guerra (um "front" da guerra de nações), e a LiberWallet continua
  sendo o centro de contas.

## Ordem de construção

1. Node com modelo local sem API (destroi o custo em escala) — **feito**.
2. Job `game-test` com bot headless jogando.
3. Slice completo da guerra de nações em Godot com assets estilizados.
4. Kinds `game-asset` e depois `game-host` no catálogo.
5. Upgrade visual para o nível da imagem.
