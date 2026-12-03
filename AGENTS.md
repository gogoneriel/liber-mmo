# LiberEther MMO

[`docs/design/vision.md`](docs/design/vision.md) is the picture of the game. It wins for nation names, colors, and classes.

Before any game task, read that file and the public roadmap. No login:

`GET https://wallet.liberether.com/api/game-build/roadmap`

That JSON is the same queue as the Progresso da construção tab. Build only items with `status: building`. Leave `needed` meshes and `next` skill effects alone. An empty `tasks` list means Pain has no live task id yet.

Node briefs promise points only. Do not merge a pull request from this laptop.
