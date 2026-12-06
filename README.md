<p align="center"><img src="https://raw.githubusercontent.com/jeftezmont/kernel/main/public/icons/kernel-192.png" width="96" alt="KERNEL"></p>

<h1 align="center">KERNEL para iOS</h1>

<p align="center">
  <b>Port nativo en Swift del roguelite cyberpunk KERNEL, para iPhone y iPad en horizontal.</b><br>
  <i>The native Swift port of the KERNEL cyberpunk roguelite, for iPhone and iPad in landscape.</i><br><br>
  Versión web / Web version: <a href="https://kernel.jeftezmont.me">kernel.jeftezmont.me</a> · <a href="https://github.com/jeftezmont/kernel">jeftezmont/kernel</a>
</p>

<p align="center">
  <img alt="Swift" src="https://img.shields.io/badge/Swift-F05138?logo=swift&logoColor=white">
  <img alt="SwiftUI" src="https://img.shields.io/badge/UI-SwiftUI-0A84FF?logo=swift&logoColor=white">
  <img alt="iOS" src="https://img.shields.io/badge/iOS-27.2%2B-000000?logo=apple&logoColor=white">
  <img alt="Dispositivos" src="https://img.shields.io/badge/iPhone%20%2B%20iPad-horizontal-lightgrey">
  <img alt="TestFlight" src="https://img.shields.io/badge/TestFlight-build%204-0D96F6">
</p>

<p align="center">
  <a href="#-espa%C3%B1ol">🇲🇽 Español</a> · <a href="#-english">🇺🇸 English</a>
</p>

---

# 🇲🇽 Español

KERNEL para iOS es el port nativo en Swift del juego web [KERNEL](https://github.com/jeftezmont/kernel): bajas pisos en sectores hasta el jefe final, con look vectorial neón. La simulación, los datos y los modos del juego se portaron de TypeScript a Swift, y la interfaz es SwiftUI con Liquid Glass en menús y controles táctiles. Es solo táctil: no tiene teclado, cuentas, pantalla completa ni avisos de instalación, y no hay guardado en la nube.

## ✨ Lo que incluye

- Simulación del juego en Swift puro (`Kernel/Engine`): combate, botín, pisos, jefes y guardado local.
- Modos del juego: sectores 2 a 4, modo sin fin, eventos de piso, modos de sala y trampas.
- Interfaz en SwiftUI: menú principal, ajustes, controles, mapa, arsenal, vestidor, Ripperdoc, lore y tutorial.
- Controles táctiles con apuntado asistido, y habitaciones más grandes que en la web (`ROOM_SCALE = 1.35`) para jugar cómodo en pantalla chica.
- Pantalla de inicio con la firma animada de ISNOM y sonido sintetizado.
- Pruebas: una sonda de balance con un bot que juega pisos completos, y revisiones de la distribución de las salas.

## 🧭 Cómo está armado

```mermaid
flowchart TB
    APP["KernelApp<br/>Splash → KernelRootView"]

    subgraph UI["UI · SwiftUI"]
        KM["KernelModel<br/>estado de la app, entrada táctil, frame()"]
        V["Menús y diálogos<br/>Arsenal · Vestidor · Ripperdoc · Lore"]
        TC["TouchControlsView"]
        BR["UIBridge<br/>puente con el motor"]
    end

    subgraph EN["Engine · Swift puro"]
        CORE["Core<br/>Game, Battle, Floor, Rooms, Save"]
        DATA["Data<br/>Catalog, Powerups, Shop, Lore, Cosmetics"]
        MODES["Modes<br/>Sectores 2–4, Endless, FloorEvents, RoomModes"]
    end

    RD["Render<br/>Arena, Minimap, Bosses, ArmasV2, Title…"]

    APP --> KM
    KM --> V
    KM --> TC
    KM --> BR
    BR --> CORE
    CORE --> DATA
    CORE --> MODES
    KM --> RD
    RD --> CORE
```

La app corresponde al `src/main.ts` de la versión web: `KernelModel` porta su máquina de estados (título, juego, pausa, muerte, nivel completado, victoria).

## 🗂️ Estructura

```
Kernel.xcodeproj/        proyecto de Xcode (esquema Kernel)
Kernel/
├── KernelApp.swift      punto de entrada: splash y luego el juego
├── Engine/              motor del juego en Swift
│   ├── Core/            Game, Battle, Floor, Rooms, Save, AutoAim…
│   ├── Data/            catálogo, power-ups, tienda, lore, cosméticos, dificultad
│   └── Modes/           sectores 2–4, modo sin fin, eventos de piso, modos de sala, trampas
├── Render/              dibujo: arena, minimapa, jefes, armas, efectos, cámara táctil
├── UI/                  vistas SwiftUI, modelo de la app, controles táctiles, tema, sonido
├── Shared/Core.swift    constantes y utilidades compartidas
├── Splash/              pantalla de inicio con la firma de ISNOM
├── Assets.xcassets/     ícono y color de acento
└── KERNEL.icon/         ícono (Icon Composer)
KernelTests/             pruebas: balance y distribución de salas
KernelUITests/           pruebas de interfaz
scripts/testflight.sh    archiva y sube a TestFlight
```

## 🛠️ Correrlo

Requisitos: un Xcode con el SDK de iOS 27.2 o posterior (el destino de despliegue del proyecto es iOS 27.2).

1. Abre `Kernel.xcodeproj` en Xcode.
2. Elige el esquema **Kernel** y un simulador de iPhone o iPad (el juego es horizontal), o un dispositivo.
3. Corre con ⌘R.

Pruebas:

```bash
xcodebuild -project Kernel.xcodeproj -scheme Kernel \
  -destination 'platform=iOS Simulator,name=<SIMULADOR>' test
```

La sonda de balance completa se activa con la variable `KERNEL_BALANCE` (por ejemplo `TEST_RUNNER_KERNEL_BALANCE=<etiqueta> xcodebuild … test`); por omisión solo hace una pasada corta de humo.

## 🚀 TestFlight

`scripts/testflight.sh` sube el número de build en 1 y archiva KERNEL sin firmar, lo firma para distribución con la sesión de Xcode (Settings › Accounts) y lo sube a App Store Connect.

```bash
ASC_KEY_ID=XXXXXXXXXX ASC_ISSUER_ID=xxxxxxxx-xxxx-… scripts/testflight.sh
```

- `--no-bump` conserva el número de build; `--export-only` solo exporta el `.ipa` en `build/export`.
- Las credenciales (`ASC_KEY_ID`, `ASC_ISSUER_ID` y, si quieres, `ASC_KEY_PATH`) vienen solo del entorno; nunca se escriben en el repositorio. Los archivos `.p8` están en `.gitignore`.

## 📄 Licencia y autoría

Sin licencia publicada: todos los derechos reservados. © 2026 Jefté Montenegro · ISNOM AI Labs. Mismo equipo que la versión web: diseño de Nehemías y visual de Bez.

---

# 🇺🇸 English

KERNEL for iOS is the native Swift port of the [KERNEL](https://github.com/jeftezmont/kernel) web game: you descend floors across sectors to the final boss, with a neon vector look. The game simulation, data and modes were ported from TypeScript to Swift, and the interface is SwiftUI with Liquid Glass on menus and touch controls. It is touch-only: no keyboard, accounts, full screen or install hints, and no cloud save.

## ✨ What's in it

- Game simulation in pure Swift (`Kernel/Engine`): combat, loot, floors, bosses and local saves.
- Game modes: sectors 2 to 4, endless mode, floor events, room modes and traps.
- SwiftUI interface: main menu, settings, controls, map, arsenal, wardrobe, Ripperdoc, lore and tutorial.
- Touch controls with assisted aiming, and rooms bigger than on the web (`ROOM_SCALE = 1.35`) so it plays comfortably on a small screen.
- A splash screen with the animated ISNOM signature and synthesized sound.
- Tests: a balance probe where a bot plays whole floors, and checks of room layout.

## 🧭 How it's built

```mermaid
flowchart TB
    APP["KernelApp<br/>Splash → KernelRootView"]

    subgraph UI["UI · SwiftUI"]
        KM["KernelModel<br/>app state, touch input, frame()"]
        V["Menus and dialogs<br/>Arsenal · Wardrobe · Ripperdoc · Lore"]
        TC["TouchControlsView"]
        BR["UIBridge<br/>bridge to the engine"]
    end

    subgraph EN["Engine · pure Swift"]
        CORE["Core<br/>Game, Battle, Floor, Rooms, Save"]
        DATA["Data<br/>Catalog, Powerups, Shop, Lore, Cosmetics"]
        MODES["Modes<br/>Sectors 2–4, Endless, FloorEvents, RoomModes"]
    end

    RD["Render<br/>Arena, Minimap, Bosses, ArmasV2, Title…"]

    APP --> KM
    KM --> V
    KM --> TC
    KM --> BR
    BR --> CORE
    CORE --> DATA
    CORE --> MODES
    KM --> RD
    RD --> CORE
```

The app mirrors the web version's `src/main.ts`: `KernelModel` ports its state machine (title, play, pause, dead, floor clear, victory).

## 🗂️ Structure

```
Kernel.xcodeproj/        Xcode project (Kernel scheme)
Kernel/
├── KernelApp.swift      entry point: splash, then the game
├── Engine/              game engine in Swift
│   ├── Core/            Game, Battle, Floor, Rooms, Save, AutoAim…
│   ├── Data/            catalog, power-ups, shop, lore, cosmetics, difficulty
│   └── Modes/           sectors 2–4, endless mode, floor events, room modes, traps
├── Render/              drawing: arena, minimap, bosses, weapons, effects, touch camera
├── UI/                  SwiftUI views, app model, touch controls, theme, sound
├── Shared/Core.swift    shared constants and helpers
├── Splash/              splash screen with the ISNOM signature
├── Assets.xcassets/     icon and accent color
└── KERNEL.icon/         icon (Icon Composer)
KernelTests/             tests: balance and room layout
KernelUITests/           UI tests
scripts/testflight.sh    archive and upload to TestFlight
```

## 🛠️ Run it

Requirements: an Xcode with the iOS 27.2 SDK or later (the project's deployment target is iOS 27.2).

1. Open `Kernel.xcodeproj` in Xcode.
2. Pick the **Kernel** scheme and an iPhone or iPad simulator (the game is landscape), or a device.
3. Run with ⌘R.

Tests:

```bash
xcodebuild -project Kernel.xcodeproj -scheme Kernel \
  -destination 'platform=iOS Simulator,name=<SIMULATOR>' test
```

The full balance probe turns on with the `KERNEL_BALANCE` variable (for example `TEST_RUNNER_KERNEL_BALANCE=<label> xcodebuild … test`); by default it only does a short smoke pass.

## 🚀 TestFlight

`scripts/testflight.sh` bumps the build number by 1 and archives KERNEL unsigned, signs it for distribution with the Xcode session (Settings › Accounts) and uploads it to App Store Connect.

```bash
ASC_KEY_ID=XXXXXXXXXX ASC_ISSUER_ID=xxxxxxxx-xxxx-… scripts/testflight.sh
```

- `--no-bump` keeps the build number; `--export-only` only exports the `.ipa` into `build/export`.
- Credentials (`ASC_KEY_ID`, `ASC_ISSUER_ID` and, optionally, `ASC_KEY_PATH`) come only from the environment; they are never written to the repository. `.p8` files are in `.gitignore`.

## 📄 License and author

No published license: all rights reserved. © 2026 Jefté Montenegro · ISNOM AI Labs. Same team as the web version: design by Nehemías and visuals by Bez.
