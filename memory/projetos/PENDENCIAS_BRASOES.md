# PENDÊNCIA PARA PRÓXIMA SESSÃO — Substituir 7 Brasões de Classe Vetoriais por Arte Pintada

> [!IMPORTANT]
> **LEMBRETE AUTOMÁTICO PARA A IA (em casa / próxima sessão):**
> Os **10 brasões de Raça** e os **2 primeiros brasões de Classe (`Class_WARRIOR.tga` e `Class_PALADIN.tga`)** já foram gerados em arte pintada de alta qualidade.
> Os **7 brasões de Classe abaixo** estão atualmente com placeholders vetoriais limpos porque a cota do gerador de imagens (`HTTP 429 RESOURCE_EXHAUSTED`) esgotou durante o lote `H-0255`.
>
> **Ação pendente:** gerar os 7 brasões de classe restantes no **mesmo estilo pintado** dos demais, converter para `.tga` transparente e **substituir exatamente os arquivos listados abaixo** (nenhuma linha de código Lua precisa mudar!). Ao concluir todos os 7, marque como concluído ou remova este arquivo.

---

## Status atual dos 19 brasões (`Textures/Crests/`)

### Concluídos em arte pintada (12/19) — NÃO precisa refazer
- `Textures/Crests/Race_Human.tga`
- `Textures/Crests/Race_Dwarf.tga`
- `Textures/Crests/Race_NightElf.tga`
- `Textures/Crests/Race_Gnome.tga`
- `Textures/Crests/Race_Orc.tga`
- `Textures/Crests/Race_Undead.tga`
- `Textures/Crests/Race_Tauren.tga`
- `Textures/Crests/Race_Troll.tga`
- `Textures/Crests/Race_HighOrderSkyborne.tga`
- `Textures/Crests/Race_WindshaperSkyborne.tga`
- `Textures/Crests/Class_WARRIOR.tga`
- `Textures/Crests/Class_PALADIN.tga`

### Pendentes de upgrade para arte pintada (7/19)
Substituir exatamente estes 7 arquivos em `Textures/Crests/`:

1. **`[ ] Textures/Crests/Class_HUNTER.tga`**
   - *Brief:* Brasão heráldico de fantasia pintado à mão para **Hunter**: crânio de cervo com galhada simétrica imponente, olhos âmbar-avermelhados brilhantes, placas de couro verde-floresta, acabamento em pele de lobo e duas flechas emplumadas cruzadas atrás.
2. **`[ ] Textures/Crests/Class_ROGUE.tga`**
   - *Brief:* Brasão heráldico de fantasia pintado à mão para **Rogue**: caveira de ferro encapuzada com olhos violeta brilhantes, flanqueada por duas adagas serrilhadas curvas pingando veneno e frascos de veneno verde-tóxico brilhante na base.
3. **`[ ] Textures/Crests/Class_PRIEST.tga`**
   - *Brief:* Brasão heráldico de fantasia pintado à mão para **Priest**: rosto sereno de serafim vendado em mármore/prata, grandes asas emplumadas branco-prateadas abertas, auréola dourada luminosa acima e estandartes sagrados azul-royal abaixo.
4. **`[ ] Textures/Crests/Class_SHAMAN.tga`**
   - *Brief:* Brasão heráldico de fantasia pintado à mão para **Shaman**: cabeça esculpida de lobo espiritual em pedra escura e bronze coroada por pedra elemental dourada brilhante, braseiros de fogo vulcânico nas laterais e 4 gemas elementais (terra, fogo, água, ar) na base.
5. **`[ ] Textures/Crests/Class_MAGE.tga`**
   - *Brief:* Brasão heráldico de fantasia pintado à mão para **Mage**: grimório antigo aberto com capa de bronze e páginas rúnicas azul-ciano brilhantes, pilar central violeta-prateado com olho arcano místico e cristais de ametista flutuando acima.
6. **`[ ] Textures/Crests/Class_WARLOCK.tga`**
   - *Brief:* Brasão heráldico de fantasia pintado à mão para **Warlock**: chifres demoníacos curvos de obsidiana emoldurando um núcleo incandescente de fogo vil laranja-avermelhado, asas demoníacas de morcego abertas nas laterais e pingente de olho vil verde-esmeralda na base.
7. **`[ ] Textures/Crests/Class_DRUID.tga`**
   - *Brief:* Brasão heráldico de fantasia pintado à mão para **Druid**: madeira retorcida de carvalho antigo com musgo e galhada de cervo, lua crescente prata-ciano luminosa no centro, folhas e vinhas verde-esmeralda e medalhões de madeira âmbar na base.

---

## Especificação técnica obrigatória dos `.tga` (WoW Forever — Interface `16001`)

- **Isolamento na geração:** brasão único centralizado sobre fundo **preto sólido puro (`#000000`)**, com margem preta generosa nos 4 lados, sem texto, sem letras, sem borda de quadro e sem fumaça tocando as bordas.
- **Conversão para TGA:**
  - Dimensões: **`256x256`** (potência de 2);
  - Formato: **TGA Type 2 (Uncompressed TrueColor), 32-bit BGRA, descriptor `0x28` (origem top-left + 8 bits de alpha)**;
  - Transparência: remover apenas o fundo preto exterior por **flood-fill BFS a partir das bordas** (preservando sombras escuras internas do metal!) com suavização nas bordas, centralizando o recorte com ~6% de margem.
- **Código Lua:** já 100% pronto em `Shared/Theme.lua`, `Options.lua` e `Shared/RotationEditor.lua` — basta substituir os 7 arquivos `.tga` acima!
