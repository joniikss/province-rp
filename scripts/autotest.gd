extends Node

var main: Node
var fails := []
var shots_dir := ""

func ok(cond: bool, name: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + name)
	if not cond:
		fails.append(name)

func wait(t: float) -> void:
	await get_tree().create_timer(t).timeout

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(shots_dir + "/" + name + ".png")

func _ready() -> void:
	shots_dir = OS.get_environment("SHOTS")
	if shots_dir == "":
		shots_dir = "/tmp"
	run()

func run() -> void:
	if "--shots" in OS.get_cmdline_user_args():
		await quick_shots()
		return
	await wait(1.0)
	await shot("01_start")
	main.hud.start_screen.queue_free()
	main.hud.start_screen = null
	main._on_start("Ivan_Petrov")
	await wait(1.5)
	await shot("02_spawn")
	ok(main.player.is_on_floor(), "игрок стоит на земле")

	# walk forward
	var p0: Vector3 = main.player.global_position
	Input.action_press("up")
	await wait(1.5)
	Input.action_release("up")
	ok(main.player.global_position.distance_to(p0) > 4.0, "игрок ходит (%.1f м)" % main.player.global_position.distance_to(p0))
	await shot("03_walk")

	# enter car
	var car = main.my_cars[0]
	main.player.global_position = car.global_position - car.global_transform.basis.x * 2.0 + Vector3(0, 0.2, 0)
	await wait(0.3)
	main._toggle_car()
	ok(main.current_car == car, "сел в машину")
	ok(not main.player.visible, "игрок скрыт в машине")
	# drive: put the car on a straight road heading east
	car.global_position = main.node_pos(Vector2i(0, 3)) + Vector3(10, 0, 3.5)
	car.rotation.y = -PI / 2
	await wait(0.2)
	var c0: Vector3 = car.global_position
	Input.action_press("up")
	await wait(3.0)
	await shot("04_drive")
	Input.action_release("up")
	ok(car.global_position.distance_to(c0) > 15.0, "машина едет (%.1f м)" % car.global_position.distance_to(c0))
	ok(abs(car.position.y) < 0.01, "машина на земле")
	# steer
	var yaw0: float = car.rotation.y
	Input.action_press("up")
	Input.action_press("left")
	await wait(1.0)
	Input.action_release("left")
	Input.action_release("up")
	ok(abs(wrapf(car.rotation.y - yaw0, -PI, PI)) > 0.3, "руль работает")
	# brake
	Input.action_press("jump")
	await wait(2.0)
	Input.action_release("jump")
	ok(abs(car.speed) < 0.5, "тормоз работает")
	# wall crash: drive into a building at speed
	main._exit_car()
	ok(main.current_car == null and main.player.visible, "вышел из машины")
	var space = main.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.7
	q.shape = cap
	q.transform = Transform3D(Basis(), main.player.global_position + Vector3(0, 0.95, 0))
	q.collision_mask = 1 | 2
	ok(space.intersect_shape(q).is_empty(), "после выхода игрок не застрял в стене/машине")

	# taxi job
	main._open_place("jobcenter")
	await wait(0.2)
	await shot("05_dialog")
	main.hud.close_dialog()
	main._on_jobcenter(0)
	ok(main.job == "taxi" and main.checkpoint.visible, "устроился таксистом")
	main.player.global_position = car.global_position - car.global_transform.basis.x * 2.0 + Vector3(0, 0.2, 0)
	await wait(0.2)
	main._toggle_car()
	var m0: int = main.money
	car.global_position = main.job_target
	car.speed = 0
	await wait(0.5)
	ok(main.job_state == 1, "пассажир сел")
	car.global_position = main.job_target
	car.speed = 0
	await wait(0.5)
	ok(main.money > m0, "оплата за такси (+%d)" % (main.money - m0))
	car.speed = 0
	main._exit_car()

	# loader job
	main._on_warehouse(0)
	main.player.global_position = main.warehouse_a() + Vector3(0, 0.2, 0)
	await wait(0.5)
	ok(main.carrying, "взял ящик")
	main.player.global_position = main.warehouse_b() + Vector3(0, 0.2, 0)
	await wait(0.6)
	await shot("06_warehouse")
	main.player.global_position = main.warehouse_b() + Vector3(0, 0.2, -1.0)
	await wait(0.3)
	ok(not main.carrying, "отнёс ящик")

	# cafe
	main.hunger = 20.0
	var m1: int = main.money
	main._on_cafe(2)
	ok(main.hunger > 85.0 and main.money == m1 - 80, "поел в кафе")

	# dealer
	main.money = 100000
	var n0: int = main.my_cars.size()
	main._on_dealer(4)
	ok(main.my_cars.size() == n0 + 1 and main.money == 10000, "купил машину")
	main.money = 0
	main._on_dealer(4)
	ok(main.my_cars.size() == n0 + 1, "без денег не покупается")
	main.money = 5000

	# call car
	main.player.global_position = main.block_center(0, 0) + Vector3(0, 0.2, 26)
	await wait(0.3)
	main._on_call_car(0)
	ok(car.global_position.distance_to(main.player.global_position) < 12.0, "машина пригнана")

	# death / hospital
	main.health = 0.5
	main.hunger = 0.0
	await wait(1.5)
	ok(main.health > 90.0 and main.player.global_position.distance_to(main.hospital_point) < 3.0, "смерть -> больница")

	# save / load
	main.save_game()
	var f := FileAccess.open("user://save.json", FileAccess.READ)
	var data = JSON.parse_string(f.get_as_text())
	ok(typeof(data) == TYPE_DICTIONARY and data["cars"].size() == main.my_cars.size() and data["nick"] == "Ivan_Petrov", "сохранение")

	# traffic sanity
	await wait(4.0)
	var inside := 0
	var moving := 0
	for c in main.cars:
		if c.ai:
			if abs(c.global_position.x) < main.HALF + 10 and abs(c.global_position.z) < main.HALF + 10:
				inside += 1
			if abs(c.speed) > 1.0:
				moving += 1
	print("traffic inside=%d moving=%d total=%d" % [inside, moving, main.cars.size()])
	ok(inside == main.cars.size() - main.my_cars.size(), "трафик в пределах города")

	# admin
	main.money = 1000
	main.on_chat("/money 5000")
	ok(main.money == 1000, "без админки /money не работает")
	main.on_chat("/alogin wrong")
	ok(not main.is_admin, "неверный пароль не пускает")
	main.on_chat("/alogin " + main.ADMIN_PASSWORD)
	ok(main.is_admin, "вход в админку")
	main.on_chat("/money 250000")
	ok(main.money == 251000, "/money выдаёт деньги")
	main._on_admin(2)
	ok(main.money == 1251000, "кнопка +1 000 000")
	main.on_chat("/tp автосалон")
	await wait(0.3)
	ok(main.player.global_position.distance_to(main.places["dealer"]["pos"]) < 4.0, "/tp к месту")
	main.teleport(main.block_center(0, 0))  # inside a building -> snapped to road
	await wait(0.3)
	ok(main._spot_free(main.player.global_position), "телепорт в здание переносит на дорогу")
	main.teleport(main.node_pos(Vector2i(3, 3)) + Vector3(5, 0, 1))
	await wait(0.3)
	ok(main.player.global_position.distance_to(main.node_pos(Vector2i(3, 3)) + Vector3(5, 0.15, 1)) < 1.0, "телепорт по карте")
	var nc: int = main.my_cars.size()
	main.on_chat("/veh biznes")
	ok(main.my_cars.size() == nc + 1, "/veh создаёт машину")
	main.on_chat("/god")
	main.hunger = 1.0
	await wait(0.2)
	ok(main.hunger > 99.0, "режим бога")
	main.on_chat("/god")
	main.admin_panel()
	await wait(0.3)
	await shot("11_admin")
	main.hud.close_dialog()
	main.hud.show_map("Нажмите на карту, чтобы телепортироваться", main.teleport)
	await wait(0.3)
	await shot("12_map")
	main.hud.close_dialog()

	# close-up of people & cars
	main.set_hour(13)
	main.player.global_position = main.spawn_point
	main.player.model.rotation.y = 0.0
	main.cam.yaw = PI
	main.cam.pitch = -0.12
	await wait(0.8)
	await shot("13_player_face")
	main.player.global_position = main.dealer_center + Vector3(-9, 0.2, 7)
	main.cam.yaw = PI * 0.9
	main.cam.pitch = -0.25
	await wait(1.0)
	await shot("14_cars")
	# street view with peds
	main.player.global_position = main.block_center(3, 2) + Vector3(-20, 0.2, 26)
	main.cam.yaw = PI / 2
	main.cam.pitch = -0.15
	await wait(1.5)
	await shot("15_street")

	# views
	main.player.global_position = main.block_center(2, 3) + Vector3(0, 0.2, 30)
	main.cam.yaw = PI
	await wait(1.0)
	await shot("07_cafe")
	main.player.global_position = main.dealer_center + Vector3(0, 0.2, 30)
	main.cam.yaw = 0
	await wait(1.0)
	await shot("08_dealer")
	main.game_minutes = 23 * 60
	await wait(1.0)
	await shot("09_night")
	main.game_minutes = 12 * 60
	main.cam.pitch = -1.0
	main.cam.dist = 30
	await wait(0.5)
	main._on_menu(2)
	await wait(0.3)
	await shot("10_help")
	print("FPS: ", Engine.get_frames_per_second())
	print("RESULT: %d failed %s" % [fails.size(), str(fails)])
	get_tree().quit()


func quick_shots() -> void:
	await wait(0.5)
	main.hud.start_screen.queue_free()
	main.hud.start_screen = null
	main._on_start("Ivan_Petrov")
	var hour := int(OS.get_environment("HOUR")) if OS.get_environment("HOUR") != "" else 23
	main.set_hour(hour)
	main.player.global_position = main.block_center(3, 2) + Vector3(-20, 0.2, 26)
	main.cam.yaw = PI / 2
	main.cam.pitch = -0.15
	await wait(1.5)
	await shot("q_street_%d" % hour)
	main.player.global_position = main.spawn_point
	main.player.model.rotation.y = 0.0
	main.cam.yaw = 0.0
	main.cam.pitch = -0.05
	main.cam.dist = 2.0
	main.cam.set_process(false)
	main.cam.global_position = main.player.global_position + Vector3(0, 1.55, 0)
	main.cam.rotation = Vector3(-0.05, PI, 0)
	main.cam.camera.position = Vector3(0, 0, 1.6)
	await wait(0.6)
	await shot("q_face_%d" % hour)
	main.cam.set_process(true)
	get_tree().quit()
