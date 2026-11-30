# Combat Forever Assistant (Beta Test)

<p align="center">
  <img src="CombatForeverAssistantLOGO.jpg" alt="Combat Forever Assistant" width="900">
</p>

> **[English](#english)** · **[Português (ptBR)](#português-ptbr)**

---

## English

**Combat Forever Assistant (CFA)** is a visual combat rotation, group healer, and consumables assistant built specifically for **WoW Forever** (Interface `16001` — classic content on a modern client engine).

Based on your specialization, talents, target, resources, range, buffs/debuffs, stance/form, and combat state, CFA highlights the recommended ability on your action bars — and for healers, outlines the portrait/card of the party or raid ally who needs help.

> **100% Visual & Safe:** CFA **never** presses keys, clicks buttons, selects targets, or casts spells for you. You always stay in complete control.

### Automatic Bilingual Support (EN / ptBR)

- **Portuguese (`ptBR`):** Displayed automatically when the WoW client is set to Brazilian Portuguese (`ptBR`).
- **English (`enUS`):** Displayed automatically for **all other client languages**.
- You can also override the language manually at any time under `/cfa` → **General** → **Addon language** (or via `/cfa lang auto | en | pt`) followed by `/reload`.

---

### Beta Test Status — Supported Classes & Features (`v0.5.0-beta`)

| Class / System | Specs & Highlights |
|---|---|
| **Hunter** | **Beast Mastery, Marksmanship & Survival** — dead-zone *Disengage* detection, aspects (*Extra* tab), traps, *Hunter's Mark*, *Concussive Shot*, *Strider Kick*, pet utilities, PvP *Deterrence*, racials |
| **Shaman** | **Elemental, Enhancement & Restoration (DPS fallback)** — real weapon enchant tracking (`GetWeaponEnchantInfo`), *Lightning/Water Shield*, *Maelstrom Weapon*, configurable totems |
| **Druid** | **Balance, Feral (Bear Tank & Cat DPS) & Restoration** — form-aware unified Feral rotation, automatic **Aquatic Form** when swimming with land-form restoration, self/selected-target healing, *Mark of the Wild* & *Thorns* |
| **Priest** | **Shadow DPS, Discipline & Holy — Full Group/Raid Healer** — highlights injured/dead/debuffed allies directly on Blizzard, CompactRaid, ElvUI, Cell, Grid2 & VuhDo unit frames (Red = critical `<=35%`, Green = heal/shield, Cyan = resurrect/dispel, Yellow = out of range), checks range, then recommends the exact heal, shield, dispel, AoE heal, or out-of-combat *Resurrection* |
| **Warrior** | **Arms, Fury & Protection** — stance-aware (`Battle` / `Defensive` / `Berserker`) and rage-aware priorities, *Sunder Armor* stacking, *Shield Block*, *Overpower* / *Revenge* / *Execute*, *Battle Shout* & *Commanding Shout* |
| **Custom Rotation Editor** | Per-character priority reordering (`^`/`v`), individual ability toggles, custom condition builder (`[+] / [-]` with 6 filter axes + special predicates), icon-click bar flash test, and one-click reset |
| **Dynamic Race & Class Themes** | Clean matte dark UI with crisp outlined fonts, displaying your **Race Crest** watermark in `/cfa` and your **Class Crest** watermark in the Rotation Editor (including WoW Forever's *High Order Skyborne* and *Windshaper Skyborne*) |
| **Food, Potions & Items** | Automatically highlights the highest-tier/most valuable usable Food, Water, Combat Healing/Mana Potions, 5+ min Elixirs/Flasks/Scrolls, and custom situational rules (`[+]`) in open bags (Blizzard / ElvUI / Bagnon) and on action bars |
| **Equipment (19 Gear Slots)** | Assign usable trinkets, rings, or gear items with custom conditions and highlight them on your action bars when ready |
| **PvP Tab Assistant** | Smart `TAB` / `SHIFT+TAB` targeting enemy players inside PvP battlegrounds while keeping normal PvE targeting outside |
| **Visuals & Key Button** | 5 highlight styles (**Circle**, **Border**, **Flame**, **Lightning**, **Zoom**), per-function or single custom color, floating **Key Button** widget, minimap button, and paginated/shapeshift action bar support |

---

### Useful Slash Commands

| Command | Description |
|---|---|
| `/cfa` | Opens or closes the options menu |
| `/cfa status` | Prints active class module, detected spec, and last error (if any) |
| `/cfa lang [auto\|en\|pt]` | Shows or switches addon language (`auto`, `en`, `pt`) |
| `/cfa key` | Shows or hides the floating Key Button |
| `/cfa minimap` | Shows or hides the minimap button |
| `/cfa items` | Diagnostic dump of scanned bags, food, water, potions, and custom rules |
| `/cfa heal` | Diagnostic dump of party/raid healer triage, range, and detected unit frames |
| `/cfa theme [race X\|class X\|reset]` | Displays active Race/Class theme or previews any crest live |
| `/cfa debug [on\|off]` | Toggles rotation debug logging and prints node-by-node evaluation |
| `/cfa res [spellID]` | Dumps secret-safe resource readings (`MANA`, `RAGE`, `ENERGY`, `FOCUS`, `COMBO_POINTS`) |
| `/cfa probe` | Dumps WoW Forever client APIs used by the engine |

---

### Installation

1. **CurseForge App:** Search for **Combat Forever Assistant** and click **Install**.
2. **Manual / GitHub:** Download the ZIP from the `main` branch, extract it, ensure the folder is named **`CombatForeverAssistant`** (without `-main`), and place it inside `Interface\AddOns\`.
   - Verify the path: `Interface\AddOns\CombatForeverAssistant\CombatForeverAssistant.toc`.
3. Launch **WoW Forever**, enable the addon in the AddOns list, and type `/cfa` in chat.

### Requirements

- **WoW Forever** — Interface **`16001`**.
- Zero external dependencies. Compatible with Blizzard default UI, ElvUI, Bagnon, Cell, Grid2, and VuhDo.

### Credits & License

- **Created & maintained by:** Marcus Maracajá
- **AI Production Partners:** **Gemini Pro** and **Inkling 2 Small Free (OpenCode)**
- **License:** [MIT](LICENSE) — © 2026 Marcus Maracajá.
- **Beta Test Release:** Feedback, suggestions, and bug reports are very welcome on CurseForge and GitHub!

---

## Português (ptBR)

O **Combat Forever Assistant (CFA)** é um assistente visual de rotação de combate, curandeiro em grupo e consumíveis criado especialmente para o **WoW Forever** (Interface `16001` — conteúdo clássico em engine moderna).

Com base na sua especialização, talentos, alvo, recursos, alcance, buffs/debuffs, postura/forma e estado de combate, o CFA destaca a habilidade recomendada nas suas barras de ação — e, para curandeiros, contorna o retrato/quadro do aliado do grupo ou raide que precisa de ajuda.

> **100% Visual e Seguro:** O CFA **nunca** aperta teclas, clica em botões, troca de alvo ou conjura magias por você. Você continua sempre no controle total.

### Suporte Bilíngue Automático (ptBR / English)

- **Português (`ptBR`):** Exibido automaticamente quando o cliente do WoW está em Português do Brasil (`ptBR`).
- **Inglês (`enUS`):** Exibido automaticamente em **todos os demais idiomas de cliente**.
- Você também pode trocar o idioma manualmente em `/cfa` → **Geral** → **Idioma do addon** (ou via `/cfa lang auto | en | pt`) seguido de `/reload`.

---

### Status Beta Teste — Classes e Recursos Suportados (`v0.5.0-beta`)

- **Caçador (Hunter):** *Beast Mastery*, *Marksmanship* e *Survival* (zona morta com *Fuga*, aba Extra de Aspectos, armadilhas, *Marca do Caçador*, *Tiro Concussivo*, *Chute de Moa*, utilidades de pet, *Coibição* em PvP e raciais).
- **Xamã (Shaman):** *Elemental*, *Aperfeiçoamento* e *Restauração (fallback DPS)* (detecção real de encantamento de arma, *Escudo Relampejante / de Água*, *Arma da Voragem* e totens configuráveis).
- **Druida (Druid):** *Equilíbrio*, *Feral (Urso Tank e Gato DPS)*, *Restauração* e **Forma Aquática automática** ao nadar com retorno à forma terrestre anterior.
- **Sacerdote (Priest):** *Sombras DPS*, *Disciplina* e *Sagrado* — **Curandeiro completo em Grupo/Raide** com contorno pulsante no retrato/cartão dos aliados (Blizzard, CompactRaid, ElvUI, Cell, Grid2 e VuhDo), checagem de alcance e recomendação inteligente de curas, escudos, dispels, curas em área e *Ressurreição* fora de combate.
- **Guerreiro (Warrior):** *Armas*, *Fúria* e *Proteção* (rotações por postura e raiva, *Fender Armadura*, *Bloquear com Escudo*, *Sobrepor* / *Revanche* / *Executar* e brados).
- **Editor de Rotação Personalizado:** reordenação de prioridade (`^`/`v`), liga/desliga por habilidade, condições personalizadas (`[+] / [-]`), teste de flash no ícone e restauração padrão por personagem.
- **Temas Dinâmicos por Raça e Classe:** fundo escuro limpo, fontes com contorno para máxima leitura, marca d'água do **Brasão da Raça** no `/cfa` e do **Brasão da Classe** no Editor de Rotação (incluindo *High Order Skyborne* e *Windshaper Skyborne*).
- **Food, Potions, Itens + Equipamentos (19 slots):** destaca automaticamente a melhor Comida, Água, Poções de Vida/Mana, Elixires/Frascos/Pergaminhos (5+ min) e regras situacionais nas bolsas abertas (Blizzard / ElvUI / Bagnon) e nas barras de ação.
- **Assistente de TAB em PvP, 5 Estilos de Destaque e Botão de Tecla:** Círculo, Moldura, Chama, Raio e Zoom, widget flutuante da tecla e botão do minimapa.

### Comandos Principais no Chat

- `/cfa` (menu) · `/cfa status` · `/cfa lang [auto|en|pt]` · `/cfa key` · `/cfa minimap` · `/cfa items` · `/cfa heal` · `/cfa theme` · `/cfa debug` · `/cfa res` · `/cfa probe`

### Instalação

1. **Pelo CurseForge:** procure por **Combat Forever Assistant** e clique em **Instalar**.
2. **Manual (GitHub):** baixe o ZIP da branch `main`, extraia, renomeie a pasta para **`CombatForeverAssistant`** (remova o `-main`) e coloque em `Interface\AddOns\`.
3. Abra o **WoW Forever**, ative o addon na lista e digite `/cfa`.

### Créditos e Licença

- **Criado e mantido por:** Marcus Maracajá
- **Produção com apoio de IA:** **Gemini Pro** e **Inkling 2 Small Free (OpenCode)**
- **Licença:** [MIT](LICENSE) — © 2026 Marcus Maracajá.
- **Versão Beta Teste:** sugestões e relatos de bugs são muito bem-vindos no CurseForge e no GitHub!
