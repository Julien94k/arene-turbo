# La bibliothèque native

`turbo.dll` relie Godot à [RocketGPU](https://github.com/thecosmicskye/RocketGPU) et fait jouer les bots.

| Fichier | Rôle |
|---|---|
| `pilote.cpp` | Classe Godot `PiloteTurbo` : jusqu'à 6 voitures, ballon, dalles de turbo, collisions du terrain |
| `bots.hpp` | Observations (233 nombres), réseau de neurones et choix parmi 90 actions |
| `plans.patch` | Modification de RocketGPU : garder les plans du sol, du plafond et des côtés avec un terrain sur mesure |
| `convertir_bots.py` | Convertit les poids de ByteBotpack en `arene/bots/*.bin` |
| `bin/` | Bibliothèque compilée pour Windows x64 |

CMake télécharge RocketGPU et godot-cpp aux révisions fixées dans `CMakeLists.txt`.

## Compiler sous Windows

Avec Git et [uv](https://docs.astral.sh/uv/), depuis la racine du projet dans PowerShell :

```powershell
$atelier = Join-Path $env:TEMP ("turbo-" + [guid]::NewGuid().ToString("N"))
$src = (Resolve-Path turbo).Path
uv venv "$atelier/venv" --python 3.11
uv pip install --python "$atelier/venv/Scripts/python.exe" ziglang==0.14.1 cmake==3.31.6 ninja
$env:PATH = "$atelier/venv/Scripts;$atelier/venv/Lib/site-packages/ziglang;$env:PATH"
cmake -S $src -B "$atelier/build" -G Ninja "-DCMAKE_TOOLCHAIN_FILE=$src/zig.cmake" -DCMAKE_BUILD_TYPE=Release "-DPython3_EXECUTABLE=$atelier/venv/Scripts/python.exe"
cmake --build "$atelier/build" -j 6
cmake --install "$atelier/build" --prefix $src
```

## Compiler sous Linux

Avec CMake et un compilateur C++17, sans `zig.cmake`. Cette cible n'a pas été testée.

```bash
cmake -S turbo -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build -j
cmake --install build --prefix turbo
```

## Refaire les fichiers des bots

```bash
git clone https://github.com/SubparN0va/ByteBotpack
python turbo/convertir_bots.py ByteBotpack
```

Le script contrôle les empreintes des fichiers et n'exécute rien de leur contenu.
