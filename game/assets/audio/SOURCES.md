# Внешние аудиозаписи

Почти все звуки в `game/assets/audio/` синтезируются скриптом `tools/audio/gen_audio.py`.
Исключения — файлы ниже: это реальные записи с лицензией **CC0 1.0 (Public Domain Dedication)**,
которые обработаны вручную. `gen_audio.py` их не перегенерирует (их нет в `registry()`).
Шаги и перезарядку нарезает из записей `tools/audio/cut_recordings.py`: он сам скачивает исходники, срезает низ,
выравнивает громкость и ставит щелчки под анимацию. Менять нужно скрипт, а не готовые файлы.

Лицензия CC0 не требует указания авторства и разрешает коммерческое использование.
Авторы указаны из вежливости и для прослеживаемости.

| Файл в игре | Исходник | Автор | Страница | Лицензия | Что сделано |
|---|---|---|---|---|---|
| `zipper_down.wav` | «Zipper on pants» (Freesound #264529; Zoom H2, ~9,8 с, несколько движений молнии на брюках) | Yellowbear | https://freesound.org/people/Yellowbear/sounds/264529/ | CC0 1.0 — https://creativecommons.org/publicdomain/zero/1.0/ | Взято одно движение молнии (~0,23–0,75 с исходника). Стерео → моно, 48 → 44,1 кГц, ФВЧ 100 Гц, убран DC, обрезана тишина, fade-in 4 мс / fade-out 30 мс, нормализация пика до −1 dBFS, 16-bit PCM. |
| `zipper_up.wav` | Он же (Freesound #264529) | Yellowbear | https://freesound.org/people/Yellowbear/sounds/264529/ | CC0 1.0 | Другое движение молнии (~4,47–4,84 с исходника, нарастание и резкая остановка в конце). То же, что выше, плюс мягкий лимитер (tanh) на финальном пике, чтобы громкость была близка к `zipper_down`. |
| `piss_stream_loop.wav` | «Peeing/Water dripping on soil» (Freesound #264530; Zoom H2, ~30 с; струя на землю/снег, теги `soil`, `snow`, `ground`, `stream`) | Yellowbear | https://freesound.org/people/Yellowbear/sounds/264530/ | CC0 1.0 | Взят самый ровный участок 1,5–4,8 с. Стерео → моно, 48 → 44,1 кГц, ФВЧ 120 Гц, убран DC, лимитер коротких всплесков (порог 3×RMS), бесшовный цикл кроссфейдом хвоста в начало (equal-power, 250 мс), нормализация пика до −1 dBFS, 16-bit PCM. Итоговая длина ≈ 3,05 с. |
| `explosion_finale.wav` (слой 1) | «Explosion Pine Forest 200m» (Freesound #734094; Zoom H4n Pro, исходник 48 кГц стерео) | modusmogulus | https://freesound.org/people/modusmogulus/sounds/734094/ | CC0 1.0 — https://creativecommons.org/publicdomain/zero/1.0/ | Атака совмещена со вспышкой; удар взят на скоростях 1,0×, 0,74× и 0,5× (вес), повторён на 0,62× для прихода ударной волны; короткие яркие фрагменты взрыва — обломки. |
| `explosion_finale.wav` (слой 2) | «Thunder med crack roll 77mel 190414.flac» (Freesound #574416; стерео 48 кГц, пара EM172) | TRP | https://freesound.org/people/TRP/sounds/574416/ | CC0 1.0 | Треск с ~2,89 с и ~3,92 с, длинный перекат 10–13,5 с замедлен до 0,6×/0,5× — рёв огненного шара и хвост; отдельные раскаты — обломки. |
| `ak_mag_out.wav`, `ak_mag_in.wav` | «AK-47 Assault Rifle being unloaded and reloaded» (Freesound #674742) | serøutōnin//deprivəd | https://freesound.org/people/serøutōnin--deprivəd/sounds/674742/ | CC0 1.0 | Магазин вынут: 0,05–0,60 с исходника, вставлен: 0,93–1,50 с. |
| `shell_insert_1..3.wav`, `shotgun_reload.wav` | «Loading Shotgun.wav» (Freesound #673317) | Dentrabert | https://freesound.org/people/Dentrabert/sounds/673317/ | CC0 1.0 | Три патрона входят в магазин дробовика. Убраны гул ниже 160 Гц и шум записи. |
| `shotgun_pump.wav`, `shotgun_reload.wav` | «Remington 870 12 gauge shotgun pump racking cha chock» (Freesound #755495) | TotallyPhilip | https://freesound.org/people/TotallyPhilip/sounds/755495/ | CC0 1.0 | Одно движение цевья, 1,28–1,95 с. |
| `launcher_reload.wav` | «Inserting a rocket into an RPG-7 rocket launcher; full sequence» (Freesound #725401) | serøutōnin//deprivəd | https://freesound.org/people/serøutōnin--deprivəd/sounds/725401/ | CC0 1.0 | Граната входит в трубу (6,10–6,90 с) и два щелчка замка (7,22–7,80 с). |
| `footstep_snow_1..6.wav` | «Footsteps_Mountain_Boots_Snow_Walk_Mono.wav» (Freesound #613849) | Nox_Sound | https://freesound.org/people/Nox_Sound/sounds/613849/ | CC0 1.0 | Шесть шагов по снегу. |
| `footstep_asphalt_1..6.wav` | «Foley Footsteps Asphalt Foley Makers» (Freesound #800336) | FoleyMakers | https://freesound.org/people/FoleyMakers/sounds/800336/ | CC0 1.0 | Шесть шагов по асфальту. |
| `footstep_stone_1..6.wav` | «Footsteps - Stone, Rock, Concrete, Cement» (Freesound #813622) | SecureSubset | https://freesound.org/people/SecureSubset/sounds/813622/ | CC0 1.0 | Шесть шагов по бетонной плите. |
| `footstep_tile_1..6.wav` | «Footsteps_Boots_Tile_Mono.wav» (Freesound #530588) | Nox_Sound | https://freesound.org/people/Nox_Sound/sounds/530588/ | CC0 1.0 | Шесть шагов по плитке. |
| `footstep_lino_1..6.wav` | «Footsteps Sneaker Linoleum» (Freesound #546826) | Kinoton | https://freesound.org/people/Kinoton/sounds/546826/ | CC0 1.0 | Шесть шагов по линолеуму. |
| `footstep_ice_1..6.wav` | «Footsteps on frozen lake» (Freesound #732880) | SoundsLikeYukon | https://freesound.org/people/SoundsLikeYukon/sounds/732880/ | CC0 1.0 | Шесть шагов по льду озера с тонкой коркой снега. |

`explosion_finale.wav` — ручной стереомикс из двух записей выше: 7,5 с, stereo PCM16 44,1 кГц. Синтезированы: два саб-удара с падающим тоном (105→31 Гц на вспышке, 80→28 Гц на ударной волне) с насыщением, чтобы бас был слышен и на маленьких динамиках; шумовой рёв с медленной турбулентностью; обратная реверберация вспышки и нарастающий воздух перед ударной волной (~4,53 с); порыв ветра с закрывающимся фильтром; эхо холмов. Параллельное насыщение низа, моно ниже ~120 Гц, компрессия, лимитер; около −10 LUFS, true peak −1 dBTP. Хвост плавно затухает до музыки.

Исходники взяты как публичные HQ-превью Freesound (MP3), поэтому исходное качество — lossy.
Сами исходные файлы в репозиторий не включены.
Голоса бабок (`granny_blind_*`) и остальные звуки — процедурные, внешних источников не имеют.
