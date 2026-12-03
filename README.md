# Combat Forever Assistant (Beta Test)

<p align="center">
  <img src="CombatForeverAssistantLOGO.jpg" alt="Combat Forever Assistant" width="900">
</p>

> **English** (below) · **Português (ptBR)** (scroll down)

---

## English

**Combat Forever Assistant (CFA)** is a visual combat rotation, group healer, and consumables assistant built specifically for **WoW Forever** (Interface `16001` — classic content on a modern client engine).

Based on your specialization, talents, target, resources, range, buffs/debuffs, stance/form, and combat state, CFA highlights the recommended ability on your action bars — and for healers, outlines the portrait/card of the party or raid ally who needs help.

> **100% Visual & Safe:** CFA **never** presses keys, clicks buttons, selects targets, or casts spells for you. You always stay in complete control.

### Automatic Bilingual Support (EN / ptBR)

- **Portuguese (`ptBR`):** Displayed automatically when the WoW client is set to Brazilian Portuguese (`ptBR`).
- **English (`enUS`):** Displayed automatically for **all other client languages**.
- You can also override the language manually at any time under `/cfa` → **General** → **Addon language** (or via `/cfa lang auto`, `/cfa lang en`, `/cfa lang pt`) followed by `/reload`.

---

### Supported Classes & Core Systems (`v0.5.0-beta`)

| Class / System | Specs & Highlights |
|---|---|
| **Hunter** | **Beast Mastery, Marksmanship & Survival** — dead-zone *Disengage* detection, aspects (*Extra* tab), traps (*Explosive* / *Immolation*), *Hunter's Mark*, *Concussive Shot*, *Strider Kick*, pet utilities, PvP *Deterrence*, racials |
| **Shaman** | **Elemental, Enhancement & Restoration (DPS fallback)** — real weapon enchant tracking (`GetWeaponEnchantInfo`), *Lightning/Water Shield*, *Maelstrom Weapon*, configurable totems |
| **Druid** | **Balance, Feral (Bear Tank & Cat DPS) & Restoration** — form-aware unified Feral rotation, automatic **Aquatic Form** when swimming with land-form restoration, self/selected-target healing, *Mark of the Wild* & *Thorns* |
| **Priest** | **Shadow DPS, Discipline & Holy — Full Group/Raid Healer** — highlights injured, dead, or debuffed allies directly on Blizzard, CompactRaid, ElvUI, Cell, Grid2 & VuhDo unit frames, checks range, and recommends the exact heal, shield, dispel, AoE heal, or out-of-combat *Resurrection* |
| **Warrior** | **Arms, Fury & Protection** — stance-aware (`Battle` / `Defensive` / `Berserker`) and rage-aware priorities, *Sunder Armor* stacking, *Shield Block*, *Overpower* / *Revenge* / *Execute*, *Battle Shout* & *Commanding Shout* |
| **Custom Rotation Editor** | Per-character priority reordering (`^`/`v`), individual ability toggles, custom condition builder (`[+] / [-]` with 6 filter axes + special predicates), icon-click bar flash test, and one-click reset |
| **Dynamic Race & Class Themes** | Clean matte dark UI with crisp outlined fonts, displaying all **19 original hand-painted crests**: your **Race Crest** watermark in `/cfa` (including WoW Forever's *High Order Skyborne* and *Windshaper Skyborne*) and your **Class Crest** watermark in the Rotation Editor |
| **Food, Potions & Items** | Automatically highlights the highest-tier/most valuable usable Food, Water, Combat Healing/Mana Potions, 5+ min Elixirs/Flasks/Scrolls, and custom situational rules (`[+]`) in open bags (Blizzard / ElvUI / Bagnon) and on action bars |
| **Equipment (19 Gear Slots)** | Assign usable trinkets, rings, or gear items with custom conditions and highlight them on your action bars when ready |
| **PvP Tab Assistant** | Smart `TAB` / `SHIFT+TAB` targeting enemy players inside PvP battlegrounds while keeping normal PvE targeting outside |
| **Visuals & Key Button** | 5 highlight styles (**Circle**, **Border**, **Flame**, **Lightning**, **Zoom**), per-function or single custom color, floating **Key Button** widget, minimap button, and full **Blizzard, ElvUI, Bartender4 & Dominos** action bar support |

---

### Color Legend

| Context | Color | Meaning |
|---|---|---|
| **Action Bars** | Red / Orange / Yellow / Green / Cyan | Damage / AoE / Interrupt / Defensive & Heal / Utility & Buffs |
| **Healer Unit Frames** | Red (pulsing) | Critical ally (`<= 35%` HP) — click immediately! |
| **Healer Unit Frames** | Green | Ally needs heal or proactive tank shield |
| **Healer Unit Frames** | Cyan | Out-of-combat *Resurrection* or *Dispel* (Magic / Disease) |
| **Healer Unit Frames** | Yellow | Ally needs help but is **out of range** — move closer! |

---

### Useful Slash Commands

| Command | Description |
|---|---|
| `/cfa` | Opens or closes the options menu |
| `/cfa status` | Prints active class module, detected spec, and last error (if any) |
| `/cfa lang [auto / en / pt]` | Shows or switches addon language (`auto`, `en`, `pt`) |
| `/cfa key` | Shows or hides the floating Key Button |
| `/cfa minimap` | Shows or hides the minimap button |
| `/cfa items` | Diagnostic dump of scanned bags, food, water, potions, and custom rules |
| `/cfa heal` | Diagnostic dump of party/raid healer triage, range, and detected unit frames |
| `/cfa theme [race X / class X / reset]` | Displays active Race/Class theme or previews any crest live |
| `/cfa debug [on / off]` | Toggles rotation debug logging and prints node-by-node evaluation |
| `/cfa res [spellID]` | Dumps secret-safe resource readings (`MANA`, `RAGE`, `ENERGY`, `FOCUS`, `COMBO_POINTS`) |
| `/cfa probe` | Dumps WoW Forever client APIs used by the engine |

---

### Installation & Requirements

1. **CurseForge App (Recommended):** Search for **Combat Forever Assistant** and click **Install**.
2. **Manual (GitHub):** Download the ZIP from the `main` branch, extract it, ensure the folder is named **`CombatForeverAssistant`** (without `-main`), and place it inside `Interface\AddOns\`.
   - Verify the path: `Interface\AddOns\CombatForeverAssistant\CombatForeverAssistant.toc`.
3. Launch **WoW Forever** (Interface **`16001`**), enable the addon, and type `/cfa`.
- **Dependencies:** None. Compatible with Blizzard default UI, **ElvUI**, **Bartender4**, **Dominos**, **Bagnon**, **Cell**, **Grid2**, and **VuhDo**.

### What's New (`v0.5.0-beta`)

- **5 playable class modules:** Hunter (BM/MM/SV), Shaman (Ele/Enh/Resto DPS), Druid (Balance/Feral/Resto + Auto Aquatic Form), Priest (Shadow/Disc/Holy DPS & full Group/Raid Healer), and Warrior (Arms/Fury/Protection).
- **Group/Raid Healer Engine:** Outlines injured/dead/debuffed allies on party & raid frames, checks range, and recommends the ideal heal, shield, dispel, or resurrection.
- **19/19 Original Hand-Painted Crests:** Dynamic Race Crest watermark in `/cfa` and Class Crest watermark in the Rotation Editor, with crisp outlined fonts.
- **Action Bar & Bag Addon Compatibility:** Full support for Blizzard default UI, ElvUI, Bartender4, Dominos, Bagnon, Cell, Grid2, and VuhDo.
- **Automatic Bilingual UI (EN / ptBR)** + manual language selector in `/cfa` → General.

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
- Você também pode trocar o idioma manualmente em `/cfa` → **Geral** → **Idioma do addon** (ou via `/cfa lang auto`, `/cfa lang en`, `/cfa lang pt`) seguido de `/reload`.

---

### Classes e Recursos Suportados (`v0.5.0-beta`)

| Classe / Sistema | Specs e Destaques |
|---|---|
| **Caçador (Hunter)** | **Feras, Precisão e Sobrevivência** — zona morta com *Fuga*, aba Extra de Aspectos, armadilhas (*Explosiva* / *Imolação*), *Marca do Caçador*, *Tiro Concussivo*, *Chute de Moa*, utilidades de pet, *Coibição* em PvP e raciais |
| **Xamã (Shaman)** | **Elemental, Aperfeiçoamento e Restauração (fallback DPS)** — detecção real de encantamento de arma (`GetWeaponEnchantInfo`), *Escudo Relampejante / de Água*, *Arma da Voragem* e totens configuráveis |
| **Druida (Druid)** | **Equilíbrio, Feral (Urso Tank e Gato DPS) e Restauração** — rotação Feral unificada por forma, **Forma Aquática automática** ao nadar com retorno à forma terrestre anterior, cura no alvo selecionado, *Marca do Indomado* e *Espinhos* |
| **Sacerdote (Priest)** | **Sombras DPS, Disciplina e Sagrado — Curandeiro completo em Grupo/Raide** — contorna aliados feridos, mortos ou com debuff nos quadros da Blizzard, CompactRaid, ElvUI, Cell, Grid2 e VuhDo, verifica o alcance e recomenda a cura, escudo, dispel, cura em área ou *Ressurreição* ideal |
| **Guerreiro (Warrior)** | **Armas, Fúria e Proteção** — prioridades por postura (`Batalha` / `Defensiva` / `Berserker`) e raiva, *Fender Armadura*, *Bloquear com Escudo*, *Sobrepor* / *Revanche* / *Executar*, *Brado de Batalha* e *Brado de Comando* |
| **Editor de Rotação Personalizado** | Reordenação de prioridade (`^`/`v`), liga/desliga individual, criador de condições (`[+] / [-]` com 6 eixos + predicados especiais), teste de flash ao clicar no ícone e restauração padrão por personagem |
| **Temas Dinâmicos de Raça e Classe** | Interface escura fosca limpa com fontes contornadas, exibindo os **19 brasões originais pintados**: **Brasão da Raça** no `/cfa` (incluindo *High Order Skyborne* e *Windshaper Skyborne*) e **Brasão da Classe** no Editor de Rotação |
| **Food, Potions, Itens** | Destaca automaticamente a melhor Comida, Água, Poções de Combate (Vida/Mana), Elixires/Frascos/Pergaminhos (5+ min) e regras situacionais (`[+]`) nas bolsas abertas (Blizzard / ElvUI / Bagnon) e nas barras de ação |
| **Equipamentos (19 Slots)** | Configure berloques, anéis ou equipamentos usáveis com condições personalizadas para brilharem na barra quando prontos |
| **Assistente de TAB em PvP** | Remapeia `TAB` / `SHIFT+TAB` para mirar apenas jogadores inimigos dentro de campos de batalha PvP, mantendo o comportamento normal em PvE |
| **Visual e Botão de Tecla** | 5 estilos (**Círculo**, **Moldura**, **Chama**, **Raio**, **Zoom**), cores por função ou cor única, widget flutuante de **Tecla**, botão do minimapa e compatibilidade com **Blizzard, ElvUI, Bartender4 e Dominos** |

---

### Legenda de Cores

| Contexto | Cor | Significado |
|---|---|---|
| **Barras de Ação** | Vermelho / Laranja / Amarelo / Verde / Ciano | Dano / Área (AoE) / Interrupção / Defensivo e Cura / Utilidade e Buffs |
| **Quadros de Grupo (Healer)** | Vermelho (pulsante) | Aliado em estado crítico (`<= 35%` de vida) — clique já! |
| **Quadros de Grupo (Healer)** | Verde | Aliado precisa de cura ou escudo preventivo no tanque |
| **Quadros de Grupo (Healer)** | Ciano | *Ressurreição* fora de combate ou *Dispel* (Magia / Doença) |
| **Quadros de Grupo (Healer)** | Amarelo | Aliado precisa de ajuda, mas está **fora de alcance** — aproxime-se! |

---

### Comandos Úteis no Chat

| Comando | Descrição |
|---|---|
| `/cfa` | Abre ou fecha a janela de opções |
| `/cfa status` | Mostra o módulo ativo, spec detectada e último erro (se houver) |
| `/cfa lang [auto / en / pt]` | Mostra ou altera o idioma do addon (`auto`, `en`, `pt`) |
| `/cfa key` | Mostra ou oculta o Botão de Tecla flutuante |
| `/cfa minimap` | Mostra ou oculta o botão do minimapa |
| `/cfa items` | Diagnóstico completo das bolsas, comida, água, poções e regras |
| `/cfa heal` | Diagnóstico da triagem de grupo/raide, alcance e quadros detectados |
| `/cfa theme [race X / class X / reset]` | Mostra o tema atual ou pré-visualiza qualquer brasão ao vivo |
| `/cfa debug [on / off]` | Liga/desliga logs de debug e imprime avaliação nó-a-nó da rotação |
| `/cfa res [spellID]` | Mostra leitura segura de recursos (`MANA`, `RAGE`, `ENERGY`, `FOCUS`, `COMBO_POINTS`) |
| `/cfa probe` | Exibe as APIs do cliente WoW Forever usadas pelo motor |

---

### Instalação e Requisitos

1. **Pelo CurseForge App (Recomendado):** procure por **Combat Forever Assistant** e clique em **Instalar**.
2. **Manual (GitHub):** baixe o ZIP da branch `main`, extraia, renomeie a pasta para **`CombatForeverAssistant`** (remova o `-main`) e coloque em `Interface\AddOns\`.
3. Abra o **WoW Forever** (Interface **`16001`**), ative o addon e digite `/cfa`.
- **Dependências:** Nenhuma. Compatível com interface padrão Blizzard, **ElvUI**, **Bartender4**, **Dominos**, **Bagnon**, **Cell**, **Grid2** e **VuhDo**.

### Créditos e Licença

- **Criado e mantido por:** Marcus Maracajá
- **Produção com apoio de IA:** **Gemini Pro** e **Inkling 2 Small Free (OpenCode)**
- **Licença:** [MIT](LICENSE) — © 2026 Marcus Maracajá.
- **Versão Beta Teste:** sugestões e relatos de bugs são muito bem-vindos no CurseForge e no GitHub!
