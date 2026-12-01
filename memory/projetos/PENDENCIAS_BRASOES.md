# CONCLUÍDO (H-0257) — Todos os 19 Brasões em Arte Pintada!

> [!NOTE]
> **CONCLUÍDO em 2026-11-30 (H-0257):** Todos os **10 brasões de Raça** e todos os **9 brasões de Classe** (`19/19`) agora estão em arte pintada de alta qualidade, convertidos em `.tga` 256×256 Type 2 32-bit BGRA transparente (descriptor `0x28`, flood-fill BFS a partir das bordas com anti-alias e 6% de margem).

---

## Status final dos 19 brasões (`Textures/Crests/`)

### Concluídos em arte pintada (19/19)
- `[x]` `Textures/Crests/Race_Human.tga`
- `[x]` `Textures/Crests/Race_Dwarf.tga`
- `[x]` `Textures/Crests/Race_NightElf.tga`
- `[x]` `Textures/Crests/Race_Gnome.tga`
- `[x]` `Textures/Crests/Race_Orc.tga`
- `[x]` `Textures/Crests/Race_Undead.tga`
- `[x]` `Textures/Crests/Race_Tauren.tga`
- `[x]` `Textures/Crests/Race_Troll.tga`
- `[x]` `Textures/Crests/Race_HighOrderSkyborne.tga`
- `[x]` `Textures/Crests/Race_WindshaperSkyborne.tga`
- `[x]` `Textures/Crests/Class_WARRIOR.tga`
- `[x]` `Textures/Crests/Class_PALADIN.tga`
- `[x]` `Textures/Crests/Class_HUNTER.tga` *(H-0257)*
- `[x]` `Textures/Crests/Class_ROGUE.tga` *(H-0257)*
- `[x]` `Textures/Crests/Class_PRIEST.tga` *(H-0257)*
- `[x]` `Textures/Crests/Class_SHAMAN.tga` *(H-0257)*
- `[x]` `Textures/Crests/Class_MAGE.tga` *(H-0257)*
- `[x]` `Textures/Crests/Class_WARLOCK.tga` *(H-0257)*
- `[x]` `Textures/Crests/Class_DRUID.tga` *(H-0257)*

---

## Especificação técnica obrigatória dos `.tga` (WoW Forever — Interface `16001`)

- **Isolamento na geração:** brasão único centralizado sobre fundo **preto sólido puro (`#000000`)**, com margem preta generosa nos 4 lados, sem texto, sem letras, sem borda de quadro e sem fumaça tocando as bordas.
- **Conversão para TGA:**
  - Dimensões: **`256x256`** (potência de 2);
  - Formato: **TGA Type 2 (Uncompressed TrueColor), 32-bit BGRA, descriptor `0x28` (origem top-left + 8 bits de alpha)**;
  - Transparência: remover apenas o fundo preto exterior por **flood-fill BFS a partir das bordas** (preservando sombras escuras internas do metal!) com suavização nas bordas, centralizando o recorte com ~6% de margem.
- **Código Lua:** já 100% pronto em `Shared/Theme.lua`, `Options.lua` e `Shared/RotationEditor.lua` — basta substituir os 7 arquivos `.tga` acima!
