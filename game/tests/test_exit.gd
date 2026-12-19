extends RefCounted
## Чистое завершение теста: quit(get_tree(), code, player). Вызывать без await.
## Останавливает звук (Audio.stop_all() и петля слайда игрока) и ставит сцену на паузу, затем даёт
## аудиомикшеру обработать остановку и движку освободить ссылки, и только после этого вызывает tree.quit(code).

const MAX_WAIT_MS := 120   # реальное время ожидания микшера (игровое при --fixed-fps не годится)
const MIXES := 2           # столько реальных смен аудиобуфера хотим увидеть


static func quit(tree: SceneTree, code: int, player: Player) -> void:
	if is_instance_valid(player):
		player.controls_enabled = false   # сеттер гасит петлю слайда и эмиттеры
	Audio.stop_all()
	tree.paused = true
	var t0 := Time.get_ticks_msec()
	var last := AudioServer.get_time_since_last_mix()
	var mixes := 0
	# --fixed-fps / --quit-after считают кадры, не время: headless без паузы пролетает тысячи кадров
	# за эти 120 мс и внешний quit срабатывает раньше нашего кода выхода; тут же отдаём время потоку ОС.
	var headless := DisplayServer.get_name() == "headless"
	while mixes < MIXES and Time.get_ticks_msec() - t0 < MAX_WAIT_MS:
		if headless:
			OS.delay_msec(5)
		await tree.process_frame
		var now := AudioServer.get_time_since_last_mix()
		if now < last:        # счётчик сбросился: микшер обработал очередной буфер
			mixes += 1
		last = now
	await tree.process_frame
	await tree.process_frame
	tree.quit(code)
