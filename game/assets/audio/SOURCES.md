# Внешние аудиозаписи

Почти все звуки в `game/assets/audio/` синтезируются скриптом `tools/audio/gen_audio.py`.
Исключения — файлы ниже: это реальные записи с лицензией **CC0 1.0 (Public Domain Dedication)**,
которые обработаны вручную. `gen_audio.py` их не перегенерирует (их нет в `registry()`).

Лицензия CC0 не требует указания авторства и разрешает коммерческое использование.
Авторы указаны из вежливости и для прослеживаемости.

| Файл в игре | Исходник | Автор | Страница | Лицензия | Что сделано |
|---|---|---|---|---|---|
| `zipper_down.wav` | «Zipper on pants» (Freesound #264529; Zoom H2, ~9,8 с, несколько движений молнии на брюках) | Yellowbear | https://freesound.org/people/Yellowbear/sounds/264529/ | CC0 1.0 — https://creativecommons.org/publicdomain/zero/1.0/ | Взято одно движение молнии (~0,23–0,75 с исходника). Стерео → моно, 48 → 44,1 кГц, ФВЧ 100 Гц, убран DC, обрезана тишина, fade-in 4 мс / fade-out 30 мс, нормализация пика до −1 dBFS, 16-bit PCM. |
| `zipper_up.wav` | Он же (Freesound #264529) | Yellowbear | https://freesound.org/people/Yellowbear/sounds/264529/ | CC0 1.0 | Другое движение молнии (~4,47–4,84 с исходника, нарастание и резкая остановка в конце). То же, что выше, плюс мягкий лимитер (tanh) на финальном пике, чтобы громкость была близка к `zipper_down`. |
| `piss_stream_loop.wav` | «Peeing/Water dripping on soil» (Freesound #264530; Zoom H2, ~30 с; струя на землю/снег, теги `soil`, `snow`, `ground`, `stream`) | Yellowbear | https://freesound.org/people/Yellowbear/sounds/264530/ | CC0 1.0 | Взят самый ровный участок 1,5–4,8 с. Стерео → моно, 48 → 44,1 кГц, ФВЧ 120 Гц, убран DC, лимитер коротких всплесков (порог 3×RMS), бесшовный цикл кроссфейдом хвоста в начало (equal-power, 250 мс), нормализация пика до −1 dBFS, 16-bit PCM. Итоговая длина ≈ 3,05 с. |
| `explosion_finale.wav` (слой 1) | «Explosion Pine Forest 200m» (Freesound #734094; Zoom H4n Pro, исходник 48 кГц стерео) | modusmogulus | https://freesound.org/people/modusmogulus/sounds/734094/ | CC0 1.0 — https://creativecommons.org/publicdomain/zero/1.0/ | Основной удар и отражения леса; выделен верх атаки; основной слой замедлен до 0,673×. |
| `explosion_finale.wav` (слой 2) | «Thunder med crack roll 77mel 190414.flac» (Freesound #574416; стерео 48 кГц, пара EM172) | TRP | https://freesound.org/people/TRP/sounds/574416/ | CC0 1.0 | Фрагмент раската с ~2,89 с; слои на разных скоростях; отфильтрован. |

`explosion_finale.wav` — ручной стереомикс из двух записей выше: 7,5 с, stereo PCM16 44,1 кГц. В общий микс добавлены низкочастотный гул, эхо и воздушный порыв на проходе ударной волны у камеры (~4,53 с). Хвост плавно затухает до музыки.

Исходники взяты как публичные HQ-превью Freesound (MP3), поэтому исходное качество — lossy.
Сами исходные файлы в репозиторий не включены.
Голоса бабок (`granny_blind_*`) и остальные звуки — процедурные, внешних источников не имеют.
