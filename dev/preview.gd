extends Node3D
const Human = preload("res://scripts/human.gd")
const Car = preload("res://scripts/car.gd")
func _ready():
	var env := WorldEnvironment.new(); var e := Environment.new()
	e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.5,0.6,0.7)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.6,0.65,0.7); e.ambient_light_energy = 0.6
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.environment = e; add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation = Vector3(-0.8, 0.5, 0); sun.shadow_enabled = true; add_child(sun)
	var g := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(20,20); g.mesh = pm; add_child(g)
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	var hs := []
	for i in 5:
		var h := Human.new(); add_child(h)
		var cfg := Human.random_config(rng)
		if i == 0: cfg["hair"] = "cap"
		h.build(cfg); h.position = Vector3(-2 + i, 0, 0); h.rotation.y = 0.3 if i % 2 == 0 else -0.3
		hs.append(h)
	var ids := ["lastochka", "buhanka", "comfort", "biznes", "molniya"]
	var cols := [Color(0.85,0.8,0.65), Color(0.3,0.4,0.25), Color(0.6,0.05,0.05), Color(0.05,0.05,0.06), Color(0.95,0.7,0.05)]
	for i in 5:
		var c := Car.new(); c.setup(ids[i], cols[i]); c.set_physics_process(false); add_child(c)
		c.position = Vector3(-6 + i * 3, 0, 4); c.rotation.y = 2.4
	var cam := Camera3D.new(); cam.position = Vector3(0, 2.6, -5.5); add_child(cam); cam.look_at(Vector3(0, 0.9, 2))
	for k in 20:
		for j in hs.size():
			hs[j].animate(1.0/30.0, [0.0, 1.5, 4.5, 8.0, 0.0][j])
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("OUT"))
	cam.position = Vector3(0.4, 1.65, -0.9); cam.look_at(Vector3(-0.0, 1.55, 0))
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("OUT").replace(".png","_face.png"))
	cam.position = Vector3(-3.0, 1.6, 0.0); cam.look_at(Vector3(-3, 0.7, 4))
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("OUT").replace(".png","_car.png"))
	get_tree().quit()
