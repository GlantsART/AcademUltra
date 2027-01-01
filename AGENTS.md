# Правила работы с репозиторием (для всех моделей и агентов)

То же самое написано в `CLAUDE.md`: менять оба файла вместе.

Godot 4.7.2 (GDScript, Forward+), проект игры — в `game/`. Линтера, CI и общей команды «все тесты» нет: проверка — это тестовые сцены из `game/tests/`. Описание игры и все отладочные параметры — в `README.md`, сюжет — в `IDEAS.md`.

## Git

- Репозиторий: https://github.com/GlantsART/AcademUltra, `origin`. В другие репозитории не отправлять и новые не создавать без просьбы.
- Рабочая ветка — `feat`. В `main` вливать `feat` только по просьбе владельца. Большая работа — в `feature/<имя>` от `origin/feat`; вливать в `feat` только по просьбе владельца.
- В коммит — только файлы по делу (`git add <файлы>`), сообщение на русском или английском: что и зачем.
- Push отклонён — `git pull --rebase origin <ветка>` и повторить. Без `--force`, историю не переписывать.
- Не добавлять строки `Co-Authored-By` с именами моделей.
- Десятки изменённых `*.import` в `git status` — только окончания строк (их переписывает Godot). Не коммитить. Но у нового ассета коммитить его `.import`, у нового скрипта — его `.gd.uid`.
- Не коммитить секреты, `build/*.exe` (больше 100 МБ, GitHub не примет), `game/.godot/`, временные файлы.

## Запуск

- `godot --path game`, параметры игры — после `--`. Пути `D:\programs\...` и `D:\Blender` в README — с другого компьютера, брать `godot` из PATH.
- После новых или изменённых ассетов, после `build_akadem.py` и после слияния с ассетами: `godot --headless --path game --import`. Упал на выходе — повторить.
- Не больше двух процессов Godot одновременно (требование владельца). Запуск с окном захватывает мышь: где можно, добавлять `--headless`.
- Снимок места без игры руками: `godot --path game -- --skipintro --god --cam=x,y,z --look=x,y,z --shot=C:/abs/x.png --frames=90`. Список параметров — в начале `game/scripts/debug_tools.gd`.
- Сборка `.exe` — команда в README. Нужен обычный редактор Godot (не mono) и шаблоны `4.7.2.stable`.

## Тесты

- Сначала отдельная папка данных, иначе тест может затереть сохранение и достижения игрока: `$env:APPDATA = "$env:TEMP\academ_test"; mkdir $env:APPDATA -Force`. `achievements`, `controls`, `tutorial`, `dev_mode`, `review_fixes` в настоящей папке не запускаются (код 97).
- Тесты беззвучны и с окном: `game.gd` глушит шину `Master` при запуске сцены или скрипта из `res://tests/`.
- Один тест: `godot --headless --fixed-fps 60 --path game res://tests/<имя>.tscn`. Режимы — в первых строках его `.gd`, список команд — в README, «Отладочные запуски». Код выхода 0 — прошёл.
- Без `--fixed-fps` запускать `dev_mode`, `difficulty`, `playthrough`, `movement_regression`, `duel_pose`; `missions_ngu_dorm` и `checkpoints.gd` — с `--max-fps 120`. Навигация собирается в реальном времени (~2 с), при ускоренном времени тест её не дожидается.
- `ending_sequence` требует режим: `-- --escape-win`, `--timeout-loss`, `--foot-loss` или `--foot-win`. `combat_smoke`, `inspect`, `marks` запускать с `-- --skipintro`. `mission_duel` (`--lose`, `--blind`), `mission_rage` (`--throw`), `cheese_drone` (`--case=`), `difficulty` (`--screen`, `--difficulty=`) за один запуск проверяют только один вариант.
- `checkpoints.gd` — без сцены: `godot --headless --max-fps 120 --path game --script res://tests/checkpoints.gd -- --mission=3`. В таких скриптах имена классов, которые обращаются к автозагрузке `Game`, в типах не писать — не скомпилируется.
- Строка `SCRIPT ERROR` или `Parse Error` в выводе — результат недействителен, даже если тест дошёл до конца. Новый тест завершать через `test_exit.gd` (`quit`): он превращает ошибку скрипта в ненулевой код. Если тест пишет файлы игрока, первым делом вызвать `players_folder`.
- Проверку мелкого исправления добавлять в `review_fixes.gd` и убеждаться, что на старом коде она падает.
- Что гонять: бабки — `granny_jump`, `crowd_regression`, `bugfix_regression`, `review_fixes`, `kind_core`, `kind_jar`, `kind_moon`, `kind_basin`, `kind_elder`, `kind_spawns`, `kind_raid`; игрок — `movement_regression`, `combat_smoke`, `inspect`, `marks`, `piss_smoke`; дрон и спасение — `cheese_drone`, `stuck_rescue`; город — `building_collision`, `plot_border`, `door_spots`; меню — `menu_action`, `dev_mode`, `difficulty`, `casual_help`, `controls`; достижения и обучение — `achievements`, `tutorial`; сюжет — `missions_ngu_dorm`, `altar_passages`, `scooter_leap`, `mission_*`, `yarche_balance`, `ending_sequence`, `checkpoints.gd`; СУНЦ и «Приказ 67» — `order_67`, `sunc_walk`, `checkpoints.gd` с `--mission=order`; весь маршрут — `playthrough` (`-- --from=0 --to=2`).
- Скорость: `powershell -ExecutionPolicy Bypass -File tools\bench\bench.ps1` (малый, ~2 мин) или с `-Full` (~12 мин), результат дописывается в `BENCHMARKS.md` — закоммитить его. Открывает окно игры; для скрытого запуска и очереди — `-Runner <обёртка.ps1>`. Чтобы оценить правку, мерить старую и новую версии подряд. `BENCHMARKS.md` руками не править.
- Меню и экраны посмотреть глазами: `godot --path game res://tests/menu_view.tscn -- --out=<папка> --size=2560x1600`.

## Устройство

- Главное меню → `difficulty.tscn` → экран загрузки (`loading_screen.gd`) → `main.tscn`. В уровень из меню и после смерти попадают только через `Game.load_level()` (`game.gd`). «Продолжить игру» и клик по названию в режиме разработчика (`menu.gd`) идут в загрузку без выбора сложности. Загрузка не сбрасывает `Game.difficulty`.
- `director.gd` — сюжет, спавн, арены, чекпоинты (места — `StoryStart.SPOTS`); `granny.gd` — ИИ бабок; `mission_*.gd` — этапы.
- Смерть, «Продолжить игру» и «Миссия» в меню разработчика пересоздают сцену. Что должно пережить их, хранится в `Game.respawn`: писать в `director._save_route()`, читать в `director._ready()` с запасным значением для старых сохранений.
- `Game.dev` — `null` в обычной игре; читы проверять через `Game.cheat(&"имя")`. С режимом разработчика и с параметрами запуска `route.json` не пишется.
- Город строит кодом `akadem/akadem_world.gd` из `game/data/akadem/akadem_proto.json`. JSON создаёт `tools/akadem/build_akadem.py`, руками его не править. Ручные доработки зданий (`ngu_*.gd`, `lecture_hall.gd`) меняют `world.data` до постройки. Место без деревьев и предметов — `world._clear`, добавлять до `_build_props` и `_build_trees`.
- Достижения выдаёт автозагрузка `Achievements` (`achievements.gd`), обучение — `tutorial.gd`. Оба работают при `Game.ordinary_run()` (без параметров и тестов); в режиме разработчика (`Game.trial_run()`) — на пробу, достижения не сохраняются.
- Клавиши игрок может сменить (`controls.gd`): в коде — только действия из InputMap, в текстах для HUD — `{interact}`, а не `E`. Новое действие добавлять и в `Controls.ACTIONS`.
- Старая карта (`map_layout.json`, `tools/map`) в игре не используется.
- Слои — в начале `game.gd`. Навигация печётся по `LAYER_NAV`; стволов деревьев и крыш в ней нет. Секции `fence_section` сквозные: тело только на `LAYER_BREAKABLE`.
- `map.is_nav_ready` становится true через ~2 с после загрузки, до этого пути и `_snap_nav` ненадёжны.
- Ставить бабку: точку брать через `director._snap_nav()` (может вернуть `Vector3.INF`), рядом с игроком не ставить, проверять `director.fair_spot()` — на «Казуале» это обещание игроку. Удалять живую, которая гналась (`hunted`), — после `Achievements.let_go(g)`.
- Новые виды бабок (variant 4–7) — `kinds/*.gd` на основе `granny_kind.gd`: вид сам ведёт бабку, когда его `chase()` вернул `true`. В бой их ставит `director.pick_variant()`, вызывать после того, как место найдено; `spawn_granny(pos)` даёт только обычных.
- Пауза: `Time.get_ticks_msec()` и `create_timer(x)` в ней идут. Для сюжета — `director.elapsed` и `create_timer(x, false)`.
- `piss.stop()` снова достаёт оружие: прятать (`weapons.set_holstered(true)`) после него.
- Звук — через `Audio.play` / `play_at`. Своему плееру задать `bus` (`Music`, `Grannies`, `Effects`, `Voices`), иначе громкость из настроек на него не действует.
- Модели `.glb` и звуки создают скрипты `blender/scripts/` и `tools/audio/`: менять скрипт, а не результат. Имена узлов и оси — `blender/ASSET_SPEC.md`.

## Стиль

- GDScript: табы, комментарии короткие, на английском. Тексты в игре и README — на русском.
- Качество графики ради скорости не снижать без просьбы владельца.
- В PowerShell 5.1 читать файлы с `-Encoding UTF8`, иначе кириллица портится.
