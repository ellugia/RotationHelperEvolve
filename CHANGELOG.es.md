[English](CHANGELOG.md) | Español

# Changelog

Todos los cambios notables de **RotationHelperEvolve** se documentan en este archivo.

## [0.9.0] - 2026-12-18

Lanzamiento público inicial para **WoW Forever** (`1.60.1`, Interface `16001`).

### Panel Overview y Settings unificado (`Options/SettingsTab.lua`, `Options/Options.lua`)
- Añadida la pestaña inicial **Overview** con el emblema del addon, resumen activo de especialización/rotación/plan de talentos, controles rápidos de combate (`AoE Mode`, interruptores de Cooldowns/Interrupts/Defensives) y accesos rápidos del HUD.
- Reorganizado **Settings** en tres subpestañas (`HUD`, `Combat`, `Colors`) con tarjetas enmarcadas.
- Compactadas las tarjetas del editor de rotaciones y situacionales (`48px` colapsadas / `114px` expandidas).

### Grabador de diagnóstico opt-in (`Core/DebugTrace.lua`, `Core/Core.lua`, `UI/UI.lua`)
- Añadido grabador de vuelo de combate opt-in sin carga cuando está desactivado (`debugMode = false`), dock flotante de 2 botones (`Mark` / `Report`) y visor copiable (`/rhe debug`, `/rhe mark`, `/rhe report`).

### Adopción de debuffs huérfanos (`Game/SpellBook.lua`, `Core/Core.lua`)
- Mejorada la resolución de objetivo en `UNIT_SPELLCAST_SENT` (`target`, `softenemy`, `mouseover`, `focus`, `softfriend`) y normalización de nombres.
- Añadido `AdoptOrphanDebuffs` al cambiar de objetivo para migrar DoTs/debuffs aplicados antes de obtener el GUID del enemigo (incluyendo exclusividad entre maldiciones de Warlock).

### Empaquetado, licencia y limpieza de release
- Añadida licencia oficial **EPL-2.0** (`LICENSE`), documentación bilingüe (`README.md`, `README.es.md`, `CHANGELOG.md`, `CHANGELOG.es.md`) y atribución completa a **Ragunar** (*RotationHelper [Forever]*) y **WoWSims Forever**.
- Añadido flujo de publicación en GitHub Actions (`.github/workflows/release.yml` con `BigWigsMods/packager@v2`), endurecidos `.gitignore` y `.pkgmeta`, y lectura dinámica de versión desde el `.toc` en `Core/Core.lua`.
- Eliminados `55.3 MB` de texturas antiguas sin uso en `Textures/Specs/*.tga`.

---

## Historial previo al lanzamiento

### [1.9.9-evolve.5] - 2026-12-18

#### Habilidades raciales (`Data/SpellData.lua`, `Data/Rotations.lua`, `Engine/Engine.lua`, `Engine/Buffs.lua`, `Engine/Immunity.lua`, `Game/SpellBook.lua`, `UI/Glow.lua`)
- Soporte integrado para habilidades raciales ofensivas, defensivas y de recursos en todas las rotaciones y evaluaciones del motor de combate.

#### Catálogo de Meta Builds y pipeline de actualización (`Talents/Builds.lua`, `Options/Options.lua`, `CREDITS.md`, `.pkgmeta`, `tools/`)
- Catálogo unificado de **166 presets** para las 9 clases y 27 especializaciones ordenados por `Leveling`, `PvE` y `PvP`, con atribución completa (autor, fuente, fecha de publicación y versión del juego), detección automática de consenso entre guías y avisos visuales por desfase de versión o talentos.
- Botón `Copy link`, vista de prioridad de rotación integrada en la esquina inferior izquierda de `Meta Builds` con desplazamiento independiente y archivos de crédito/empaquetado (`CREDITS.md`, `.pkgmeta`).
- Pipeline reproducible de extracción y validación en `tools/` (`sync_wowsims.ps1`, `external_guides.json`, `build_presets.ps1`, `UPDATE_PROTOCOL.md` y snapshots en `tools/sources/`).

#### Auto Rotation basada en talentos (`Data/Rotations.lua`, `Engine/Custom.lua`, `Engine/Engine.lua`, `Game/Spec.lua`, `Options/Options.lua`)
- Generador dinámico `Auto Rotation` basado en los talentos activos del jugador, con evaluación de condiciones por talento (`step.talent` / `step.noTalent`), aviso general de fiabilidad y acceso directo `Use Auto Rotation` desde planes manuales.

#### Asistente de leveleo y árboles de talentos (`Talents/TalentWindow.lua`, `Talents/Trees.lua`, `Core/Core.lua`, `Options/SettingsTab.lua`, `Options/Options.lua`)
- Barra inteligente integrada en la ventana de talentos del juego (`talentHelper`, activa por defecto solo cuando hay puntos sin gastar): barra inferior centrada entre separadores simétricos, brillo animado nativo (`ProcLoop`) sobre el siguiente talento recomendado y aviso en el chat al subir de nivel.
- Tooltips nativos con descripción y escalado dinámico por rango (`GameTooltip:SetTraitEntry`) con refresco inmediato tras cada clic.
- Botón `Reset`, contador superior derecho `XX / 51` y límite duro de `51` puntos en planes manuales, copia de builds y recorte automático.

#### Verificación
- Validación completa con `luac5.1` (`19/19`), `luacheck` (`0` warnings / `0` errors) y las 8 suites de pruebas automatizadas en Lua (`TESTS_FAILED=0`).

### [1.9.9-evolve.4] - 2026-12-17

#### Asignación por spec y Dual Spec (`Game/Spec.lua`, `Engine/Custom.lua`, `Core/Core.lua`, `Options/Options.lua`)
- Rotación asignada de forma independiente por grupo de talentos (`Primary` / `Secondary`) y rama (`1:spec` / `2:spec` en `bySpec`), cambiando automáticamente al alternar de grupo incluso si ambos comparten la misma rama (ej. PvE vs PvP).
- Migración automática de asignaciones previas y escucha de `ACTIVE_PLAYER_SPECIALIZATION_CHANGED` y `PLAYER_SPECIALIZATION_CHANGED`.
- Eliminados el selector manual de `Style` / variantes y las 28 rotaciones duplicadas `RH ...` en `Data/Rotations.lua` y `Data/SpellData.lua`; cabecera y lista en `Options/Options.lua` muestran `Primary (<Spec>)` / `Secondary (<Spec>)` y el botón `Use for Primary` / `Use for Secondary`.

#### Ventana unificada de Talentos y Meta Builds (`Talents/Trees.lua`, `Options/Options.lua`, `UI/UI.lua`)
- `Meta Builds` integrado dentro de la misma ventana (`Talents & Builds`), eliminando el popup separado.
- Lectura nativa de árboles de talentos en WoW Forever (`C_SpecializationInfo` + `C_Traits`): filtrado de nodos ocultos (`isVisible == false`) y fuera de lienzo, separación de 3 ramas por huecos, rejilla global de filas y flechas de prerequisito desde `visibleEdges`.
- Eliminación de imágenes de fondo (`specArt` / `SetTreeArt`), escalado dinámico de iconos para aprovechar todo el espacio disponible, bordes octogonales nativos (`talents-node-square-*`) con rangos verdes/amarillos sin ceros, y tira horizontal compacta `Order:` (`56px`) con scroll, tooltip de rama/fila/columna y resaltado en el árbol.

### [1.9.9-evolve.3] - 2026-12-16

#### Filtrado de casteos no cortables (`SpellBook.lua`, `Engine.lua`, `Custom.lua`, `BarsUI.lua`, `Glow.lua`)
- Captura nativa del booleano secreto `notInterruptible` de `UnitCastingInfo` / `UnitChannelInfo` en WoW Forever (`16001`) y soporte completo de `UNIT_SPELLCAST_NOT_INTERRUPTIBLE` aunque el nombre del hechizo sea visible.
- Ocultación en cliente C++ mediante `SetAlphaFromBoolean(notInterruptible, 0, 1)` sobre un contenedor máscara de los tiles de `Interrupt` en el HUD Evolve (`secretMask`) y sobre los brillos en barras de acción.
- Centrado de la fila superior sin desplazamientos ni huecos cuando el casteo enemigo es gris (no cortable), evitando además filtrar `Interrupt:` en la etiqueta de texto inferior y preservando el brillo normal si la habilidad compartida corresponde a la rotación principal (ej. `Earth Shock`).

### [1.9.9-evolve.2] - 2026-12-15

#### Interfaz nativa WoW Forever (`Options/Options.lua`, `Options/SettingsTab.lua`, `UI/UI.lua`, `Textures/logo.tga`)
- Ventana de configuración unificada con marco nativo `PortraitFrameTemplateNoCloseButton`, paneles `InsetFrameTemplate`, botones `UIPanelButtonTemplate`, botón de cierre elevado (`FrameLevel >= 600`) y strata `DIALOG` para mantenerse siempre por encima del HUD.
- Cinco pestañas laterales derechas (`LargeSideTabButtonTemplate`): `HUD Evolve` (por defecto), `Rotations`, `Situational`, `Settings` y `Talents & Builds` (con separador).
- Cabecera rápida contextual (`Rot:`, `AoE:`, `Role:` solo en híbridos, `Style:` solo cuando la spec tiene variantes) con tooltips y retrato dinámico de spec; cresta superior centrada con el logotipo propio (`Textures/logo.tga`).
- Panel `HUD Evolve` equilibrado en 2 columnas (switches, sliders sin colisiones, control segmentado y rejilla de colores en 2 columnas), lista lateral y tarjetas de pasos rediseñadas sin caja negra opaca, estado vacío guiado en `Talents & Builds` y ventana `Meta Builds` migrada al marco nativo.
- Botón del minimapa actualizado: clic izquierdo abre la ventana unificada y clic derecho bloquea/desbloquea la posición del HUD.

#### Integración de talentos opt-in (`Core/Core.lua`, `Talents/TalentWindow.lua`)
- Barra `RHE` en la ventana de talentos del juego (`N`) desactivada por defecto (`talentWindowBar = false`), activable de forma opcional desde `Settings`.

#### Eliminación del helper legacy y limpieza (`RotationHelperEvolve.toc`, `UI/Overlay.lua`, `UI/UI.lua`, `Engine/Engine.lua`, `Core/Core.lua`, `Options/SettingsTab.lua`)
- Eliminados `UI/Overlay.lua` (tira clásica y modo Dual), el mini-panel flotante `RotationHelperEvolveFrame`, `ns.AoePick`, el importador `Import from RH` y sus claves legacy en SavedVariables; conservados los brillos en barras de acción (`barGlow` / `UI/Glow.lua`).
- Corregidos `/rhe hud` y `/rhe lock` para controlar directamente el HUD Evolve.
- Verificación completa: `luac5.1` (19/19), `luacheck` (0 warnings / 0 errors) y smoke test automatizado de UI.

### [1.9.9-evolve.1] - 2026-12-15

Base: **RotationHelper [Forever] 1.9.9** (por Ragunar).

#### Aislamiento y compatibilidad (`RotationHelperEvolve`)
- Aislamiento completo respecto al addon original (`RotationHelperEvolveDB`, `RotationHelperEvolveCharDB`, comandos `/rhe` y `/rotationhelperevolve`, frames globales, keybindings en `Bindings.xml` y evento `ROTATIONHELPEREVOLVE_RECOMMENDATION` para WeakAuras).
- Importador de configuración, rotaciones personalizadas, planes de talentos y keybinds desde el addon original mediante `/rhe importoriginal` y botón dedicado en `Settings`.
- Retirada de `OptionalDeps: RotationHelper` en `RotationHelperEvolve.toc` para alinear correctamente el listado de AddOns en el juego.

#### HUD Evolve de 2 filas (`UI/BarsUI.lua`, `Options/SettingsTab.lua`)
- Nuevo HUD centrado sobre eje vertical compartido:
  - Fila superior (*Ahora*): situacionales urgentes (Interrupt, Shield, Dispel, Root) a la izquierda con pulso y aura agresivos, seguidos de la prioridad #1, #2, stance/aura y habilidades `offGcd`.
  - Fila inferior (*Cooldowns / DoTs*): habilidades en cooldown y DoTs activos ordenados de izquierda a derecha por menor tiempo restante.
- Pool persistente de tiles con desplazamiento horizontal suave, fade por tile y fade-in / fade-out global al entrar o salir de combate.
- Retención estricta de prioridad en la fila superior cuando falta recurso (tinte azulado desaturado y pill atenuado sin glow, evitando saltos de iconos).
- Reloj nativo de GCD en 360° (`CooldownFrameTemplate`) sobre los iconos de la fila superior, omitiendo habilidades `offGcd`.
- Indicador visual de habilidad precargada para el próximo golpe (`C_Spell.IsCurrentSpell`) con borde verde-cian, glow suave y etiqueta `NEXT` (`Heroic Strike`, `Cleave`, `Maul`, `Raptor Strike`).
- Indicador de fuera de rango por hechizo en la fila superior (`C_Spell.IsSpellInRange`) con tinte y texto rojo.
- Diferenciación visual entre Cooldowns (cortina oscura descendente + línea ascendente + contador blanco) y DoTs (icono nítido + barra superior de 3px + contador rojo coral que pasa a ámbar en los últimos 3s), manteniendo los contadores de tiempo al 100% de opacidad en una capa independiente (`timeLayer`).
- Control de visibilidad fuera de combate con `HUD only in combat`: solo muestra stances/auras faltantes, buffs propios persistentes (`Demon Armor`/`Demon Skin`, armaduras de Mage, escudos de Shaman, aspectos/`Trueshot Aura`, `Inner Fire`/`Shadowform`, `Righteous Fury`) o la rotación de apertura cuando hay un enemigo vivo seleccionado.
- Rejilla propia a pantalla completa y snap magnético al desbloquear (`Shift` para posicionamiento libre), fondo transparente configurable (`barsBgAlpha`) y pestaña `Settings` reorganizada por secciones (`Evolve 2-row HUD`, `Classic Rotation Helper`, `Shared display & position`).

#### Motor de combate, DoTs y precisión WoWSims Forever (`Game/SpellBook.lua`, `Core/Core.lua`, `Engine/Engine.lua`, `Data/SpellData.lua`)
- Seguimiento de DoTs/debuffs aislado por `GUID` de cada enemigo, captura de objetivo al inicio del casteo (`UNIT_SPELLCAST_SENT` para soportar cambios con `Tab` y macros `@mouseover`), y lectura de duración real por rango y talentos vía `C_Spell.GetSpellDescription` con invalidación automática en `PLAYER_TALENT_UPDATE`.
- Reversión automática de debuffs fallidos escuchando `UNIT_COMBAT` en `"target"`, separando fallos de hechizo (`RESIST`, `IMMUNE`, `EVADE`, `DEFLECT`) de fallos cuerpo a cuerpo (`MISS`, `DODGE`, `PARRY`, `IMMUNE`, `EVADE`, `DEFLECT`) para evitar falsas reversiones por golpes de mascotas.
- Corrección del truncado de retorno múltiple de Lua en `SpellCostFor`, `Calibrate` y `ResolveStep`, restaurando el descuento real de maná en combate, los costes reducidos por talentos y el `label` de cada paso.
- Ajustes de mecánicas y recursos contrastados contra `wowsims/forever` / `gunba/wow-forever-sim`:
  - **Warrior:** ganancia instantánea de `Bloodrage` (+ *Improved Bloodrage*) y HoT de +1 rabia/s, *Anger Management*, *Shield Specialization* (`BLOCK`), fallback `WOUND`, calibración conservadora de excedente de rabia y `Reckless Swings` (+5 rabia en los próximos 4 golpes).
  - **Warlock:** recuperación real de maná con `Life Tap` (`(base + spirit) * (1 + 0.1 * improved)` + tooltip), exclusividad mutua entre `Bane of Agony` / `Bane of Doom` / `Bane of Havoc` por `GUID`, limpieza segura de `Immolate` con `Conflagrate` respetando *Shadow and Flame*, y lectura en combate de `Shadow Trance` / `Decimation` vía `SpellOverlayed`.
  - **Rogue:** regeneración 2x durante `Adrenaline Rush` (15s), ganancia de energía de `Shank` por rango (15/25) + *Flash of Steel* y puntos de combo por *Boot Knife*, y escalado de `Slice and Dice` con *Improved Slice and Dice*.
  - **Mage / Shaman / Paladin / Druid / Priest:** `SpellOverlayed` en combate para `Pyroblast` (*Heating Up*), `Ice Lance` (*Fingers of Frost*) y `Maelstrom Weapon`; debuff de `Stormstrike` (12s); `Swift Judgement` limpiando el cooldown y el coste de `Judgement`; `Inner Focus` a coste cero; y pooling Feral (`step.pool`) con soporte de `DebuffRemain` en combate.
