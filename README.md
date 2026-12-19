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
| Shift | рывок (неуязвимость, 3 заряда) — уворачивайтесь от прыгающих бабок |
| Пробел | прыжок / ручник в машине |
| E | ответить на звонок, нажать кнопку, сесть в машину |
| Enter | пропустить звонок |

## Как устроено

- `game/scripts/` — весь код: `director.gd` (сюжет, арены, спавн, таймер), `granny.gd` (ИИ, расчленение),
  `weapons.gd`, `player.gd`, `car.gd` (VehicleBody3D), `death_sequence.gd`, `ending_sequence.gd`, `hud.gd`.
- Карта игры — реальный Академгородок (см. ниже): `game/scripts/akadem/akadem_map.gd` строит его через
  `akadem_world.gd` и отдаёт режиссёру, бабкам и финалу в том же виде, что раньше `map_builder.gd`.
  Старая процедурная карта (`tools/map/gen_map.py` → `game/data/map_layout.json`) игрой больше не используется.
- `game/assets/models/*.glb` — модели из Blender. Скрипты в `blender/scripts/` (писал GPT-6.2 Astra через DeepSeek Harness),
  контракт имён и осей — `blender/ASSET_SPEC.md`. Превью — `blender/previews/`.
- Звуки и голос агента: `python tools/audio/gen_audio.py` (голос — `tools/audio/gen_voice.ps1`, Microsoft Pavel).

### Реальный Академгородок

Реальный район у НГУ (зона обведена на `tools/akadem/reference/yandex_outline.png`), собранный из данных
OpenStreetMap. Расстояния сжаты ×0.8, дома — ×0.9 вокруг своего центра (где мешают дороги или соседи — ×0.85/0.8).

В игре (этап 3) — маршрут из `IDEAS.md`, пока везде обычная зачистка бабок:
старт на Жемчужной × Университетском → остановка «Цветной проезд» → дворы Цветного проезда → новый корпус НГУ →
общага №4 → Дом учёных → площадка у «Ярче!» → красная кнопка → «Нива» у входа → по улицам за границу зоны.
- Бабки появляются у подъездов (выходят из дверей) и на лавочках (сидят, пока Антон не подойдёт ~18 м),
  и в аренах, и по пути между ними; на открытом месте — только если рядом нет ни двери, ни лавочки.
- «Ярче!» — модель магазина с кнопкой внутри, поставлена на место дома из OSM (фасадом на его фасад).
- Дорога побега — кратчайший путь по реальным улицам от магазина за границу зоны (~870 м); с неё убраны
  припаркованные машины, граница открывается, когда Антон садится в «Ниву».
- Навигация бабок печётся тайлами 200×200 м в фоне, потом карта навигации собирается тоже в фоне (~2–3 с,
  пока бабки бегут напрямую). Стволы деревьев в навигацию не входят (слой `Game.LAYER_NAV`): из-за десятков
  тысяч дырок вокруг них сборка шла ~50 с, а в синхронном режиме на это время зависало окно.

Прототип для прогулок по карте (телепорты, вид сверху) — отдельная сцена:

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
- детали из кода (`game/scripts/akadem/akadem_kit.gd`): входы, балконы, вентшахты, грибки-фонари, знаки;
- новый кампус НГУ (2024), которого в тегах OSM нет: учебный корпус и досуговый центр СУНЦ (Пирогова, 4 и 4/3) —
  светлые каменные панели и окна разной ширины вразбежку; общежития №3 и №2 (Пирогова, 4/1 и 4/2) — тёмно-красный
  кирпич, окна трёх размеров, французские балконы (`OVERRIDES` в `style.py`, стили `S_MODERN`/`S_BRICK` в шейдере);
- дома, у которых в OSM указан «нижний этаж», а под ними ничего нет (так висело строение перед Домом учёных),
  ставятся на землю; мосты-переходы между корпусами и навесы остаются наверху.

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

```
godot --path game -- --skipintro --view=yarche --shot=D:/shot.png --frames=240
godot --path game -- --skipintro --grannies=6 --shoot
godot --path game -- --skipintro --cartest --runover
godot --path game -- --skipintro --flowtest --frames=1500     # финал: площадка у «Ярче!» → кнопка → толпа → прыжок с дробовика
godot --path game -- --skipintro --ambienttest --frames=3000  # бродячие бабки и вход в первую арену
godot --path game -- --skipintro --view=bench --shot=D:/b.png --frames=200   # бабки на лавочке (--view=door — у подъезда)
godot --path game -- --skipintro --escapetest --frames=1500   # кнопка → «Нива» → автопилот по дороге побега → финал
godot --path game -- --skipintro --novsync --frames=400 --shot=D:/f.png      # FPS без vsync (в консоли fps=)
godot --path game -- --frametrace --kill --restarttest       # длительность кадров при старте и после смерти
godot --path game -- --skipintro --win
```

Видео финала (Movie Maker, 30 к/с, потом обрезка ffmpeg; готовое лежит в `captures/ending.mp4`, в git не попадает):

```
godot --path game --write-movie D:/escape.avi --fixed-fps 30 -- --skipintro --escapetest --frames=1500
ffmpeg -ss 26 -i D:/escape.avi -t 24 -c:v libx264 -crf 20 -pix_fmt yuv420p -c:a aac captures/ending.mp4
```
