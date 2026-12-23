# Tinycast Mati: tus cambios sobre Tinycast Beta

La rama `mati` es la Tinycast Beta oficial (`upstream`, `abue-ammar/tinycast`) más los cambios de
este registro, cada uno en sus commits. `mati/actualizar.sh` comprueba cada hora si hay una Beta
nueva y mueve estos commits encima. Luego GitHub la compila y la prueba en tu fork (`origin`, con
`.github/workflows/mati.yml`), y tu Mac la descarga, la firma con tu certificado y la instala como
`/Applications/Tinycast Beta.app`. Por eso no hace falta tener Xcode.

Tus datos (portapapeles, notas, chats, ajustes) siguen en
`~/Library/Application Support/com.abueammar.tinycast.beta`, igual que con la Beta oficial.

Si Git no puede mover un cambio solo, o la Beta nueva ya no compila con él, el script le pide a
Claude Code que lo adapte siguiendo este registro (`mati/instrucciones-claude.md`). Si tampoco lo
consigue, te avisa con una notificación y sigues con la versión que ya tenías instalada. No lo
vuelve a intentar hasta que salga otra Beta, cambie tu rama o uses `--forzar`.

Registros: `~/Library/Logs/Tinycast-Mati/`. Uso del script: `mati/actualizar.sh --ayuda`.

## Regla para cada cambio

Cada cambio dice qué hace, qué comportamiento hay que conservar, sus archivos y cómo comprobarlo.
Al adaptarlo a una Beta nueva se conserva **el comportamiento**, no el texto exacto del parche.
Todo bloque de código propio lleva el comentario `Tinycast Mati`, para encontrarlo con
`git grep "Tinycast Mati"`. Un cambio nuevo se añade aquí en el mismo commit que su código.

## 1. Acciones rápidas en Quick AI

**Qué hace.** Al ejecutar una acción rápida personalizada (por ejemplo tu «Translate» de ⌃4, que
traduce español ↔ inglés) o el Translate integrado, Tinycast ya no abre la ventanita flotante de
resultado. Abre Quick AI con una conversación nueva y expandida, y la respuesta llega en streaming.
Puedes seguir preguntando en la misma conversación, como en el Quick AI de SuperCmd.

**Debe conservarse.**

- Solo cuando la IA está activada y la acción muestra el resultado («Preview result» activado).
  Si la acción reemplaza la selección directamente, o la IA está desactivada, todo funciona como
  en la Beta oficial.
- La selección se lee exactamente igual que en la Beta, también desde Notes o desde la app que
  quedó detrás de la paleta, con los mismos avisos si falta el permiso o no hay selección.
- El primer mensaje del chat de una acción personalizada es su nombre, sus instrucciones y
  `Text:` seguido de la selección, separados por líneas en blanco. El del Translate integrado es
  el prompt en español de `QuickActionChatPrompt.translation`, con el idioma de destino de
  Ajustes → Quick Actions, sin la región (inglés, no inglés de Argentina).
- Fix Grammar, Rewrite y Summarize conservan su panel (con diferencias y reemplazo).
- Quick AI usa su modelo y su proveedor actuales, y la conversación se guarda en el historial
  como cualquier otra de Quick AI.

**Archivos.**

- `Tinycast/Features/QuickActions/Model/QuickActionChatPrompt.swift` (nuevo).
- `Tinycast/Features/QuickActions/UI/QuickActionCoordinator.swift`: un bloque en
  `begin(_:target:)`, justo después de leer la selección y antes de crear el panel.
- `Tests/TinycastTests/Features/QuickActions/QuickActionChatPromptTests.swift` (nuevo).
- `docs/features/quick-actions.md`: la sección final.

**Comprobar.** Pruebas `QuickActionChatPromptTests`. A mano: selecciona texto en otra app y pulsa
⌃4. Se abre Quick AI con la traducción en streaming.

## 2. Sin el actualizador oficial

**Qué hace.** La app se compila con la identidad de la Beta (`com.abueammar.tinycast.beta`, el
mismo nombre y los mismos datos), pero no busca ni instala las actualizaciones oficiales, que
borrarían estos cambios. «Check for Updates…» responde que es una compilación local. Las
actualizaciones llegan solo por `mati/actualizar.sh`.

**Debe conservarse.** `ReleaseChannel.updatesItself` es falso para la Beta y verdadero para Stable.
El canal **sigue siendo `.beta`**, nunca `.development`: Tinycast lo usa para otras cosas. Desde la
0.23 decide si pregunta antes de borrar las extensiones antiguas, y con `.development` las borraría
sin preguntar.

**Archivos.**

- `Tinycast/Features/Updates/Model/ReleaseChannel.swift`: `updatesItself`.
- `docs/features/updates.md`: la sección final.
- `Tests/TinycastTests/Features/Updates/UpdatesTests.swift`: la fila de la Beta en
  `bundleIdentitySelectsWhetherAndHowTheAppUpdates`.

**Comprobar.** Pruebas `UpdatesTests`.

## 3. La carpeta `mati/` y la compilación en GitHub

Son archivos que la Beta no tiene, así que nunca chocan con ella. `.github/workflows/mati.yml` copia
los ajustes con los que `release.yml` compila la Beta oficial; si el desarrollador los cambia allí,
hay que cambiarlos también aquí.

| Archivo | Para qué |
|---|---|
| `primera-vez.sh` | Una sola vez: compila, quita la Beta de Homebrew sin borrar datos, instala la tuya y programa la tarea. |
| `actualizar.sh` | Lo que ejecuta la tarea cada hora. `--comprobar` dice cómo está todo; `--ayuda`, el resto de opciones. |
| `instalar-tarea.sh` | Instala la tarea de launchd `com.mati.tinycast-actualizar` (`--quitar` la borra). |
| `volver-a-oficial.sh` | Quita la tarea y vuelve a instalar la Beta oficial de Homebrew, con tus datos. |
| `instrucciones-claude.md` | Lo que lee Claude cuando hay que adaptar los cambios a una Beta nueva. |

La copia de trabajo y la app anterior (para volver atrás a mano) están en
`~/Library/Caches/Tinycast-Mati/`. La punta anterior de la rama queda en `refs/mati/anterior`.

## Lo que esta compilación no tiene

- **Sincronización con iCloud.** Necesita el certificado y el contenedor de iCloud del
  desarrollador. Se compila sin ella, como las compilaciones de desarrollo del propio proyecto.
- **Firma del desarrollador.** Va firmada con tu Developer ID, así que macOS mantiene
  los permisos (Accesibilidad, etc.) entre actualizaciones.
