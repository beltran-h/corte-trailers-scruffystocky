# Corte

Banco y fuentes para fabricar trailers promocionales a partir de un video maestro, sin depender de una Mac en el flujo diario. Los candidatos no se pre-cortan: son tiempos sobre el maestro. Recién los finales se cortan, se concatenan y reciben la marca de agua en **una sola pasada**.

Hay dos piezas, con el mismo algoritmo:

| Pieza | Para qué |
| --- | --- |
| Banco web (`src/lib/corte/engine.ts`) | Probar zonas, swipe y armado en el navegador |
| App iOS (`ios/TrailerCorte`) | Correr offline en el iPhone y exportar los mp4 |

El render H.264 (VideoToolbox, AAC 192 kbps, marca al 50% de ancho / 55% de opacidad / márgenes del 5%) solo existe en la app. El navegador no lo reemplaza.

## Instalar en el iPhone

Hace falta una Mac con Xcode 15 o más nuevo, y un iPhone con **iOS 17** o superior. Una Apple ID gratis alcanza para firmar; el certificado dura unos 7 días.

1. Cloná este repo en la Mac.
2. En la Terminal:

```sh
brew install xcodegen
cd ios/TrailerCorte
xcodegen generate
open TrailerCorte.xcodeproj
```

3. Conectá el iPhone por cable. En el teléfono: **Ajustes → Privacidad y seguridad → Modo de desarrollador**, activalo y reiniciá. Aceptá “Confiar en esta computadora”.
4. En Xcode, arriba, elegí el iPhone (no un simulador). En el target **TrailerCorte → Signing & Capabilities**, marcá **Automatically manage signing** y tu Apple ID como Team.
5. Si el identificador `app.corte.trailercorte` ya está tomado, cambialo a uno propio, por ejemplo `com.tunombre.corte`.
6. Run. La primera vez iOS la bloquea: **Ajustes → General → VPN y gestión de dispositivos → Confiar**.

Sin Homebrew: **File → New → Project → iOS App** (SwiftUI, Swift), borrá el `ContentView` de plantilla y arrastrá las carpetas `App`, `Domain`, `Playback`, `Render`, `Persistence` y `Features` al target. El detalle de cada archivo está en [ios/TrailerCorte/README.md](ios/TrailerCorte/README.md).

## Banco web

```sh
npm install
npm test
npm run dev
```

`npm test` incluye la paridad del motor (`src/lib/corte/engine.test.ts`): semilla 42, muestreo estratificado y armado.

## Flujo

1. Elegís el video maestro y el PNG de la marca.
2. Marcás dos zonas que no se pisan: previa (slot 01) y acción (slots 02–07).
3. Se generan sets A…Z (sugerido 14, tope 26). Cada set tiene 7 inicios. El azar es Mulberry32, reproducible.
4. Swipe: derecha sirve, izquierda no, se puede deshacer. Nada se codifica todavía.
5. Se arman los finales (si hay 12 sets o más, sugiere 8). Cada trailer abre con 03 o 04 y sigue con 01. Si falta un slot, se presta el clip aprobado menos usado.
6. En el iPhone, cada trailer sale como un mp4 más `composicion.txt`.

## Layout

```
src/lib/corte/          motor del banco (TypeScript)
src/components/corte/   estudio en el navegador
ios/TrailerCorte/       fuentes SwiftUI + AVFoundation y project.yml
public/TrailerCorte-iOS.zip
```
