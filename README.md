# Академ Ультра

Шутер в духе Doom / Ultrakill (Godot 4.7, low-poly). Бабки Академгородка обезумели. Студент Антон
прорывается через зимний район к «Ярче!», жмёт красную кнопку и уезжает по шоссе до взрыва.

## Запуск

- Открыть папку `game/` в Godot 4.7.2 и нажать F5, или:
  `D:\programs\Godot\Godot_v4.7.2-stable_win64.exe --path game`
- Готовая сборка: `build\AkademUltra.exe`, один файл, ресурсы встроены внутрь.
  Пересобрать (нужны шаблоны экспорта 4.7.2 в `%APPDATA%\Godot\export_templates\4.7.2.stable`):
  `D:\programs\Godot\Godot_v4.7.2-stable_win64_console.exe --headless --path game --export-release "Windows Desktop" ..\build\AkademUltra.exe`

## Управление

| Клавиша | Действие |
|---|---|
| WASD, мышь | ходьба, обзор |
| ЛКМ | огонь (АК — зажать). Дробовик отбрасывает бабок, выстрел себе под ноги подкидывает вверх — так можно перепрыгнуть бабку |
| 1 / 2, колесо | дробовик / АК-74 |
| R | перезарядка (патроны бесконечные, магазин — нет) |
| Shift | рывок с краткой неуязвимостью (1 из 3 зарядов) |
| Пробел + Shift | суперрывок с подбросом вверх за 2 заряда. Нажмите клавиши в любом порядке с интервалом до 0,1 с |
| Пробел | прыжок; в воздухе у стены — отскок от неё один раз до приземления; в машине — ручник |
| Ctrl на земле | нажмите и держите для скольжения. Пробел — прыжок с сохранением скорости; держите Ctrl, чтобы продолжить скольжение при приземлении |
| Ctrl в воздухе | жёсткое приземление. Без WASD персонаж остановится на месте. Для перехода в скольжение держите Ctrl и направление до касания земли |
| E | ответить на звонок, нажать кнопку, сесть в машину |
| Enter | пропустить звонок |

При жёстком приземлении снег разлетается в стороны, слышен удар, а камера ненадолго вздрагивает.
Во время скольжения из-под ног летит снег. По мере замедления меняется звук, затем персонаж переходит на шаг пригнувшись. Стартовое ускорение можно получить раз в 1,2 с.
Если для суперрывка хватает только одного заряда, сработает обычный рывок.

## Как устроено

- `game/scripts/` — весь код: `director.gd` (сюжет, арены, спавн, таймер), `granny.gd` (ИИ, расчленение),
  `weapons.gd`, `player.gd`, `car.gd` (VehicleBody3D), `map_builder.gd`, `death_sequence.gd`, `ending_sequence.gd`, `hud.gd`.
- `game/assets/models/*.glb` — модели из Blender. Скрипты в `blender/scripts/` (писал GPT-6.2 Astra через DeepSeek Harness),
  контракт имён и осей — `blender/ASSET_SPEC.md`. Превью — `blender/previews/`.
- Карта: `python tools/map/gen_map.py` → `game/data/map_layout.json` + `tools/map/preview.png`.
- Звуки и голос агента: `python tools/audio/gen_audio.py` (голос — `tools/audio/gen_voice.ps1`, Microsoft Pavel).

### Реальный Академгородок (прототип, этап 2: ассеты)

Реальный район у НГУ (зона обведена на `tools/akadem/reference/yandex_outline.png`), собранный из данных
OpenStreetMap. Расстояния сжаты ×0.8, дома — ×0.9 вокруг своего центра (где мешают дороги или соседи — ×0.85/0.8).
В основную игру пока не встроен: `main.tscn` не трогается, прототип — отдельная сцена.

```
D:\programs\Godot\Godot_v4.7.2-stable_win64.exe --path game res://scenes/akadem_proto.tscn
```

Управление: WASD/мышь, Shift — бег, Пробел — прыжок, F — полёт (Пробел/C — вверх/вниз), 1–9 — телепорт
к ключевым точкам, M/Tab — карта сверху, L — подписи, B — маяки, H — скрыть текст, F12 — скриншот, Esc — мышь.

Что есть на этапе 2:
- фасады домов: шейдер `game/scripts/akadem/facade.gdshader` (окна, панели, торцы, витрины, ленточное и
  витражное остекление); типы домов и цвета — `tools/akadem/style.py` (по тегам OSM и фото);
- ключевые точки: купол и башня нового корпуса НГУ, козырёк главного корпуса, буквы «ДОМ УЧЁНЫХ СО РАН»,
  вывеска «Ярче!», остановка «Цветной проезд», общаги №4 и №5 с табличками, мощёные площадки перед входами;
- улицы и дворы (`tools/akadem/dress.py`): детские площадки (из OSM и новые во дворах), коробки и корты,
  фонари, скамейки, контейнеры, сушилки, припаркованные машины, ограждения, сугробы, вывески магазинов
  по точкам OSM, синие адресные таблички;
- деревья: сосны, ели, берёзы и кусты (вблизи — модели из Blender, вдали — упрощённые силуэты),
  лес продлён на 420 м за границу; граница зоны невидимая (красной стены больше нет);
- детали из кода (`game/scripts/akadem/akadem_kit.gd`): входы, балконы, вентшахты, грибки-фонари, знаки.

Источники фото — `tools/akadem/REFERENCES.md`. Обновить данные:

```
python tools/akadem/fetch_osm.py      # свежий OSM в tools/akadem/cache
python tools/akadem/build_akadem.py   # -> game/data/akadem/*.json, ground.png, tools/akadem/preview.png
D:\programs\Godot\Godot_v4.7.2-stable_win64_console.exe --headless --path game --import
```

После `build_akadem.py` импорт обязателен: без него Godot покажет старую текстуру земли.

Отладка: `... akadem_proto.tscn -- --tp=yarche --fly --map --nohud --labels --shot=D:/x.png --frames=240`,
свободная камера `--at=x,y,z --look=x,y,z`, замер без vsync `--novsync` (в консоль идёт `avg60` — средний FPS
за последние 60 кадров), `--noshadow`.
Данные карты © участники OpenStreetMap, ODbL.

### Пересборка моделей

Blender в `D:\Blender` помечен низким уровнем целостности (Low Mandatory Level) и не может писать в проект.
Поэтому сборка идёт через обёртку, которая перенаправляет вывод в `%USERPROFILE%\AppData\LocalLow\UltraAcadem`
и копирует результат обратно:

```
powershell -File tools/blender/run_blender.ps1 blender/scripts/build_characters.py
D:\programs\Godot\Godot_v4.7.2-stable_win64_console.exe --headless --path game --import
```

### Отладочные запуски

Проверки из корня репозитория после первого импорта ресурсов:

```powershell
godot --headless --fixed-fps 60 --path game res://tests/movement_regression.tscn
godot --path game res://tests/combat_smoke.tscn
```

Первая команда проверяет движение, включая жёсткое приземление с направлением и без него.
Вторая запускает игру с графикой, имитирует клики ЛКМ и проверяет оба оружия, попадания,
перезарядку, прыжок с дробовика и стрельбу в скольжении. Для сохранения кадров добавьте
к ней `-- --captures=D:/shots/combat_`. Для запуска без окна добавьте `--headless` перед `--path`.

В отладочном режиме строки `FIRST_SHOT` отмечают начало первого выстрела из каждого оружия,
завершение его обработки и отрисовку кадра. При запуске с `--verbose` добавляются отметки
до и после расчёта попаданий. Если игра зависнет, до следующего запуска сохраните журнал
`%APPDATA%\Godot\app_userdata\Академ Ультра\logs\godot.log`.

Игровые сценарии:

```
godot --path game -- --skipintro --view=yarche --shot=D:/shot.png --frames=240
godot --path game -- --skipintro --grannies=6 --shoot
godot --path game -- --skipintro --cartest --runover
godot --path game -- --skipintro --flowtest --frames=1500     # финал: площадка у «Ярче!» → кнопка → толпа → прыжок с дробовика
godot --path game -- --skipintro --ambienttest --frames=3000  # бродячие бабки и вход в первую арену
godot --path game -- --skipintro --win
```
