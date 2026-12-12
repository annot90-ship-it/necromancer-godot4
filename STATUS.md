# Статус разработки (Necromancer — Irrlicht C++17)

- [x] Сгенерированы кириллические растровые шрифты (`assets/ui/font/font_ru_{11,14,18}.{png,xml}`) в формате Irrlicht.
- [x] Перенесены мировые данные, генерация рельефа, биомов, озёр и древо талантов (`src/WorldData.*`).
- [x] Перенесена система предметов, редкости, заточки, дропа и ассортимента торговца (`src/LootSystem.*`).
- [x] Реализован процедурный аудиодвижок на Windows `waveOut` (`src/AudioSystem.*`).
- [x] Подключены `cgltf`, `ufbx` и `stb_image` для загрузки `Necromancer.gltf`, `*.glb` скелетов и `*.fbx` монстров и природы (`src/ModelLoader.*`).
- [x] Перенесена боевая логика, ИИ армии до 18 миньонов, монстры/боссы, лут и 3D-превью персонажа (`src/GameWorld.*`).
- [x] Реализован WotLK-интерфейс (фреймы, миникарта, карта, инвентарь/3D-кукла, таланты, лавка, настройки, бинды) (`src/GameHUD.*`).
- [x] Настроен `CMakeLists.txt` и matrix workflow `.github/workflows/windows.yml` для сборки Windows x64 и x86 с упаковкой `assets/`.
- [ ] Сборка Windows x64/x86 EXE и тест на целевых ПК (требует запуска CI `windows-2022` после push в репозиторий `annot90-ship-it/Necromancer-Irrlicht`).
