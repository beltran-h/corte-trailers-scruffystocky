# Corte — fuentes para montar en iOS

App de iPhone, offline, para fabricar trailers a partir de un video maestro. Los candidatos no se renderizan: viven como tiempos sobre el maestro. Recién los trailers finales se cortan, se unen y reciben la marca en **una sola pasada** (`AVFoundation`, H.264, AAC 192 kbps, `+faststart`).

El algoritmo de muestreo y de armado es el mismo que corre el banco web (`src/lib/corte/engine.ts`). `TrailerCorteTests/EngineTests.swift` fija la paridad, incluida la semilla 42.

## Cómo abrir el proyecto

Hace falta Xcode 15 o posterior y [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```sh
brew install xcodegen
cd TrailerCorte
xcodegen generate
open TrailerCorte.xcodeproj
```

Elegí el team de firma en el target. iOS 17, solo iPhone, vertical.

Si el proyecto de destino ya existe, no hace falta el `xcodeproj` generado. Arrastrá los grupos de abajo al target de la app. El grupo `Domain` no importa UIKit: se puede meter en cualquier arquitectura (MVC, TCA, VIPER) antes que las pantallas.

## Qué archivo va en qué parte

| Grupo | Rol |
| --- | --- |
| `Domain/CorteTypes.swift` | Tipos, errores, marca (50% / 0.55 / márgenes 5%), inventario |
| `Domain/Mulberry32.swift` | Azar reproducible |
| `Domain/Timecode.swift` | `HH:MM:SS.ss` |
| `Domain/SetupValidation.swift` | Mínimos, no superposición, zonas sugeridas |
| `Domain/StratifiedSampler.swift` | Sets A…Z, jitter 98%, sin archivos |
| `Domain/TrailerAssembler.swift` | Préstamo por menor uso, orden de clips |
| `Domain/CompositionReport.swift` | `composicion.txt` |
| `Domain/BitrateLadder.swift` | Bitrate según altura y cantidad sugerida de finales |
| `Playback/` | Loop del maestro entre dos tiempos + vista con marca |
| `Render/HDRDetect.swift` | HLG / PQ |
| `Render/WatermarkCompositor.swift` | Capa del PNG, tone-map a bt.709 si es HDR |
| `Render/TrailerExporter.swift` | `AVMutableComposition` + `AVAssetWriter` en una pasada |
| `Persistence/SessionStore.swift` | `corte-memoria.json` por swipe, bookmark del maestro |
| `Features/` | Pantallas: importar, zonas, swipe, armar, compartir |
| `App/` | Estado y estilo |

## Flujo

1. **Fuente.** Fotos o Archivos. Sets (1–26, sugerido 14). Fragmento (sugerido 5,5 s). PNG de marca, se copia a Application Support y se reutiliza.
2. **Zonas.** Dos rangos. Al arrastrar, el reproductor busca ese cuadro. Previa y acción no se pisan. Previa ≥ 1 fragmento. Acción ≥ 6 fragmentos.
3. **Candidatos.** Cada set (letra) tiene 7 slots. El 01 sale solo de la previa. 02…07 parten la acción en 6 sextos. La ventana de inicios válidos (fin del tramo − duración) se divide en N estratos, Fisher-Yates, jitter del 98% del estrato. Si el tramo entra justo, todos los sets comparten el único inicio legal y no se consume azar.
4. **Swipe.** Loop `start → start + duración` sobre el maestro. Derecha / Sirve, izquierda / No, deshacer. Cada decisión se escribe en `corte-memoria.json`.
5. **Armado.** Elegís cuántos finales (si hay 12 sets o más, sugiere 8).
6. **Exportar.** Un mp4 por trailer más `composicion.txt`. Compartir por el share sheet.

## Reglas de armado

Validación previa: al menos un 01 aprobado y al menos un 03 o un 04.

Para el trailer `i` la letra base es la letra `i` de los sets generados (el trailer 1 es A aunque A se haya descartado entero).

- **A.** Entran los clips aprobados de esa letra.
- **B.** Si no hay 01, se presta el 01 aprobado menos usado. Empate: id `A-01` < `B-01`.
- **C.** Si no hay 03 ni 04, se presta el hook menos usado.
- **D.** Si la letra tenía los 7 aprobados, se quedan los 7. Si no, se rellena con tipos 02…07 hasta un **piso de 6**. No es un techo: si prestar el 01 deja 7 clips propios+préstamo, no se tira ninguno.
- **Orden.** Puesto 1: 03 o 04, priorizando el propio de la letra (03 antes que 04 si los dos son propios). Puesto 2: siempre el 01. El resto, 02→07, sin repetir el clip que ya abrió.

`USOS` cuenta cada vez que un fragmento entra en un trailer, propio o prestado. El siguiente préstamo elige el menor conteo. El mismo fragmento puede repetirse en otro trailer; no dentro del mismo.

## Render

- VideoToolbox H.264, perfil high, yuv420.
- Alturas: ≤720 → 4 Mbps, ≤1080 → 8, ≤1440 → 16, ≤2160 → 35, si no 45. Esta escalera no venía en el brief; está centralizada en `BitrateLadder.swift`.
- Audio AAC 192 kbps, 48 kHz, estéreo.
- `shouldOptimizeForNetworkUse` (`+faststart`).
- Si la función de transferencia es HLG o PQ, la composición pide primarias bt.709 para el tone-map a SDR.
- Marca: ancho 50% del cuadro, alto proporcional, opacidad 0.55, 5% desde la izquierda y 5% desde abajo. Coordenadas con `isGeometryFlipped = true`.

## Sesión

`Application Support/Corte/<id>/corte-memoria.json` y una copia `latest.json`. El maestro no se duplica: se guarda un bookmark. Si iOS invalida el acceso a Fotos, al reabrir el mismo nombre se retoma el swipe.

La marca queda en `watermark.png` dentro de la carpeta de la sesión.
