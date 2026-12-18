[English](README.md) | Español

# Rotation Helper Evolve

Asistente de rotación de combate, HUD en 2 filas, motor `Auto Rotation`, asistente de talentos para leveleo y catálogo verificado de meta builds diseñado específicamente para **World of Warcraft: Forever** (`1.60.1`, Interface `16001`).

Basado en **RotationHelper [Forever]** de **Ragunar** (EPL-2.0) y ajustado con referencias de mecánicas y APLs de **WoWSims Forever**.

---

## Características principales

- **HUD Evolve de 2 filas**
  - **Fila superior (*Ahora*):** situacionales urgentes (`Interrupt`, `Shield`, `Dispel`, `Root`) a la izquierda, seguidos de la prioridad #1, #2, recordatorios de stance/aura y habilidades `offGcd`.
  - **Fila inferior (*Cooldowns / DoTs*):** habilidades en cooldown y DoTs activos ordenados de izquierda a derecha por menor tiempo restante, con temporizadores diferenciados.
  - **Reloj nativo de GCD en 360°**, tinte por fuera de rango (`C_Spell.IsSpellInRange`), indicador de golpe cuerpo a cuerpo precargado (`NEXT` para `Heroic Strike`, `Cleave`, `Maul`, `Raptor Strike`) y ocultación en C++ de casteos grises no cortables (`SetAlphaFromBoolean`).
  - **Visibilidad inteligente fuera de combate:** ocultación opcional fuera de combate salvo cuando falta un buff/stance propio o hay un enemigo vivo seleccionado.
  - **Posicionamiento con snap magnético:** desbloquea con `/rhe lock` o clic derecho en el botón del minimapa (`Shift` para movimiento libre).
- **Motor de combate contrastado con WoWSims Forever**
  - Seguimiento de DoTs/debuffs por `GUID` del objetivo (captura en `UNIT_SPELLCAST_SENT`, adopción de debuffs huérfanos y reversión automática ante fallos/inmunidades).
  - Mecánicas de clase, habilidades raciales (ofensivas, defensivas y de recurso), procs (`IsSpellOverlayed`) y costes reales por talento en las 9 clases.
  - **Soporte de Dual Spec:** asignación independiente de rotaciones para `Primary` y `Secondary`, cambiando automáticamente incluso si ambos comparten rama.
- **Auto Rotation y editor personalizado**
  - Generador dinámico `Auto Rotation` según los talentos activos (`step.talent` / `step.noTalent`).
  - Editor visual integrado de rotaciones y situacionales con bloques `if`/`else` e importación/exportación `RH1`.
- **Talentos y Meta Builds verificadas (`166` presets)**
  - Árboles nativos octogonales de Forever (`C_SpecializationInfo` + `C_Traits`) para las 9 clases y 27 especializaciones.
  - **166 presets `51/51` verificados** en `Leveling`, `PvE` y `PvP` de WoWSims Forever, Zockify, Wowhead Forever y autores de Mobalytics, con atribución completa y detección de consenso.
  - **Asistente de leveleo** opt-in integrado en la ventana de talentos del juego (`N`), resaltando el siguiente talento recomendado con límite de `51` puntos.
- **Trazador de diagnóstico opt-in (`DebugTrace`)**
  - Sin impacto cuando está desactivado (`debugMode = false`). Actívalo en `Settings` o con `/rhe debug` para grabar trazas de combate (`Mark` / `Report`) y facilitar reportes de errores.
- **Aislamiento total**
  - `SavedVariables` propias (`RotationHelperEvolveDB`, `RotationHelperEvolveCharDB`), comandos `/rhe`, frames, atajos y evento de WeakAuras (`ROTATIONHELPEREVOLVE_RECOMMENDATION`) — convive sin conflictos con el `RotationHelper` original.

---

## Instalación

### Gestores de AddOns (cuando esté indexado)
- **WoWUp Hub / CurseForge / Wago:** busca **Rotation Helper Evolve** para WoW Forever (`16001`).

### Instalación manual (GitHub Releases)
1. Descarga el archivo `RotationHelperEvolve-*.zip` más reciente desde [GitHub Releases](https://github.com/ellugia/RotationHelperEvolve/releases).
2. Descomprime la carpeta `RotationHelperEvolve` en:
   `<Carpeta_WoW_Forever>/Interface/AddOns/RotationHelperEvolve`
3. Comprueba que `RotationHelperEvolve.toc` quede directamente dentro de `Interface/AddOns/RotationHelperEvolve/` (sin doble carpeta).
4. Reinicia el juego o ejecuta `/reload`.

---

## Comandos y controles

- **Botón del minimapa:** Clic izquierdo abre la ventana principal (`Overview`, `Rotations`, `Situational`, `Settings`, `Talents & Builds`); clic derecho bloquea o desbloquea el HUD Evolve.
- **Atajos de teclado:** Configurables en `Menú del juego -> Teclado -> AddOns -> Rotation Helper Evolve` (Cooldowns, Interrupts, Defensives).

| Comando | Descripción |
| --- | --- |
| `/rhe` o `/rhe toggle` | Activa o desactiva el addon |
| `/rhe options` | Abre la ventana principal de configuración |
| `/rhe hud` | Activa o desactiva el HUD Evolve de 2 filas |
| `/rhe lock` | Bloquea o desbloquea el HUD (snap magnético activo; `Shift` = libre) |
| `/rhe aoe` | Alterna el modo AoE (`auto` / `on` / `off`) |
| `/rhe role` | Alterna el rol manual (`auto` / `dps` / `tank` / `healer`) |
| `/rhe builds` | Abre `Talents & Builds` |
| `/rhe bind <English Name>` | Vincula el hechizo bajo el cursor en el libro de hechizos a su clave en inglés |
| `/rhe test` | Ilumina los brillos de las barras de acción durante 8 segundos |
| `/rhe status` | Muestra diagnóstico de rotación, objetivo y hechizos no reconocidos |
| `/rhe debug` | Activa/desactiva el grabador de trazas de combate (`Mark` / `Report`) |
| `/rhe mark [nota]` | Guarda una marca con el estado completo de combate en modo debug |
| `/rhe report` | Abre la ventana copiable del informe debug (`save` / `clear`) |

*(Comandos extra de diagnóstico: `/rhe power`, `/rhe overlay`, `/rhe range`, `/rhe enemies [watch]`, `/rhe immune`, `/rhe talents`.)*

---

## Créditos y atribución

- **RotationHelper [Forever]** de **Ragunar** ([EPL-2.0](LICENSE)) — código base original, arquitectura de sugerencia de rotación e integración inicial de talentos.
- **WoWSims Forever Contributors** — [github.com/wowsims/forever](https://github.com/wowsims/forever) — esquemas oficiales de árboles de talentos, simulaciones PvE, APLs y referencia de mecánicas de clase.
- **Creadores de guías** — **Zockify Team**, **Wowhead Forever Contributors** y autores de **Mobalytics WoW Forever**.

Consulta [CREDITS.md](CREDITS.md) para ver la tabla completa de atribución de los 166 presets.

---

## Licencia

Este proyecto se distribuye bajo la licencia **Eclipse Public License - v 2.0 (EPL-2.0)**. Consulta el archivo [LICENSE](LICENSE) para ver el texto completo.
