extends Node3D

const SPEED := 3.2
const GRANNY_SPEED := 1.9
const LOOK := 0.005
const STICK := 120.0
const CELL := 1.5
const MAP := [
	"###E###########",
	"#K....#.....KG#",
	"#.....#.......#",
	"#..##.#..##...#",
	"#.....#..##...#",
	"#.............#",
	"#.....#.......#",
	"###.######.####",
	"#.....#.......#",
	"#.##..#...##..#",
	"#.....#.......#",
	"#.............#",
	"#..##.#....#..#",
	"#..K..#..P....#",
	"###############",
]

var player: CharacterBody3D
var camera: Camera3D
var granny: Node3D
var astar := AStarGrid2D.new()
var keys: Array[Node3D] = []
var found := 0
var exit_pos := Vector3.ZERO
var label: Label
var message: Label
var heart: AudioStreamPlayer
var move_finger := -1
var look_finger := -1
var move_start := Vector2.ZERO
var move_vec := Vector2.ZERO
var time := 0.0
var ended := false
var end_time := 0.0

func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.16, 0.16, 0.24)
	env.fog_enabled = true
	env.fog_light_color = Color(0.02, 0.02, 0.04)
	env.fog_density = 0.07
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	build_house()
	build_player()
	build_ui()
	heart = AudioStreamPlayer.new()
	heart.stream = heartbeat()
	heart.volume_db = -40.0
	add_child(heart)
	heart.play()

func cell_pos(x: int, z: int) -> Vector3:
	return Vector3((x + 0.5) * CELL, 0, (z + 0.5) * CELL)

func material(dark: Color, light: Color, freq: float) -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.frequency = freq
	var ramp := Gradient.new()
	ramp.set_color(0, dark)
	ramp.set_color(1, light)
	var tex := NoiseTexture2D.new()
	tex.noise = noise
	tex.color_ramp = ramp
	tex.seamless = true
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(0.5, 0.5, 0.5)
	return mat

func plain(color: Color, glow := false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	if glow:
		mat.emission_enabled = true
		mat.emission = color
	return mat

func part(parent: Node3D, mesh: PrimitiveMesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	mesh.material = mat
	node.mesh = mesh
	node.position = pos
	parent.add_child(node)
	return node

func box(pos: Vector3, size: Vector3, mat: Material) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var mesh := BoxMesh.new()
	mesh.size = size
	part(body, mesh, Vector3.ZERO, mat)
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	shape.shape = bs
	body.add_child(shape)
	add_child(body)

func build_house() -> void:
	var wall := material(Color(0.22, 0.2, 0.17), Color(0.5, 0.46, 0.38), 0.03)
	var wood := material(Color(0.1, 0.05, 0.02), Color(0.34, 0.22, 0.12), 0.08)
	var door := material(Color(0.2, 0.02, 0.02), Color(0.45, 0.1, 0.05), 0.1)
	var w: int = MAP[0].length()
	var h: int = MAP.size()
	var total := Vector3(w * CELL, 0, h * CELL)
	box(Vector3(total.x / 2, -0.1, total.z / 2), Vector3(total.x, 0.2, total.z), wood)
	box(Vector3(total.x / 2, 3.1, total.z / 2), Vector3(total.x, 0.2, total.z), wall)

	astar.region = Rect2i(0, 0, w, h)
	astar.cell_size = Vector2(CELL, CELL)
	astar.offset = Vector2(CELL / 2, CELL / 2)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	astar.update()

	for z in h:
		for x in w:
			var c: String = MAP[z][x]
			var p := cell_pos(x, z)
			if c == "#" or c == "E":
				box(p + Vector3(0, 1.5, 0), Vector3(CELL, 3, CELL), door if c == "E" else wall)
				astar.set_point_solid(Vector2i(x, z), true)
				if c == "E":
					exit_pos = p
			elif c == "K":
				add_key(p)
			elif c == "G":
				build_granny(p)
			if c == "." and (x * 7 + z * 3) % 29 == 0:
				add_lamp(p)

func add_lamp(p: Vector3) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = p + Vector3(0, 2.6, 0)
	lamp.light_color = Color(1.0, 0.65, 0.35)
	lamp.light_energy = 0.8
	lamp.omni_range = 5.0
	add_child(lamp)

func add_key(p: Vector3) -> void:
	var key := Node3D.new()
	key.position = p + Vector3(0, 1.0, 0)
	var gold := plain(Color(1.0, 0.75, 0.1), true)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.07
	ring.outer_radius = 0.13
	var ring_node := part(key, ring, Vector3(0, 0.18, 0), gold)
	ring_node.rotation.x = PI / 2
	var stem := BoxMesh.new()
	stem.size = Vector3(0.05, 0.28, 0.05)
	part(key, stem, Vector3(0, -0.06, 0), gold)
	var tooth := BoxMesh.new()
	tooth.size = Vector3(0.12, 0.05, 0.05)
	part(key, tooth, Vector3(0.06, -0.17, 0), gold)
	add_child(key)
	keys.append(key)

func build_granny(p: Vector3) -> void:
	granny = Node3D.new()
	granny.position = p
	var cloth := material(Color(0.05, 0.04, 0.06), Color(0.25, 0.2, 0.28), 0.15)
	var skin := plain(Color(0.6, 0.62, 0.52))
	var hair := plain(Color(0.75, 0.75, 0.75))
	var dress := CylinderMesh.new()
	dress.top_radius = 0.2
	dress.bottom_radius = 0.45
	dress.height = 1.25
	part(granny, dress, Vector3(0, 0.62, 0), cloth)
	var head := SphereMesh.new()
	head.radius = 0.22
	head.height = 0.44
	part(granny, head, Vector3(0, 1.45, 0), skin)
	var bun := SphereMesh.new()
	bun.radius = 0.17
	bun.height = 0.34
	part(granny, bun, Vector3(0, 1.64, 0.1), hair)
	for side in [-1.0, 1.0]:
		var eye := SphereMesh.new()
		eye.radius = 0.035
		eye.height = 0.07
		part(granny, eye, Vector3(side * 0.08, 1.48, -0.2), plain(Color.RED, true))
		var arm := BoxMesh.new()
		arm.size = Vector3(0.1, 0.1, 0.65)
		part(granny, arm, Vector3(side * 0.27, 1.1, -0.28), skin)
	add_child(granny)

func build_player() -> void:
	player = CharacterBody3D.new()
	for z in MAP.size():
		var x: int = MAP[z].find("P")
		if x >= 0:
			player.position = cell_pos(x, z) + Vector3(0, 0.9, 0)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.7
	shape.shape = capsule
	player.add_child(shape)
	camera = Camera3D.new()
	camera.position.y = 0.7
	camera.fov = 70
	var torch := SpotLight3D.new()
	torch.spot_range = 10.0
	torch.spot_angle = 32.0
	torch.light_energy = 2.0
	camera.add_child(torch)
	player.add_child(camera)
	add_child(player)

func build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	label = Label.new()
	label.position = Vector2(30, 20)
	label.add_theme_font_size_override("font_size", 32)
	ui.add_child(label)
	message = Label.new()
	message.set_anchors_preset(Control.PRESET_FULL_RECT)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	message.add_theme_font_size_override("font_size", 44)
	message.text = "DARK HOUSE\nFind 3 keys and reach the red door\n\nDeveloped by Shashendra Nirvan"
	ui.add_child(message)

func heartbeat() -> AudioStreamWAV:
	var rate := 22050
	var data := PackedByteArray()
	data.resize(rate * 2)
	for i in rate:
		var t := float(i) / rate
		var v := 0.0
		for start in [0.0, 0.25]:
			if t >= start:
				v += sin(TAU * 55.0 * (t - start)) * exp(-(t - start) * 18.0)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = rate
	return wav

# Left half of the screen walks, right half looks around
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if ended:
			if event.pressed and time - end_time > 1.5:
				get_tree().reload_current_scene()
			return
		if event.pressed:
			if event.position.x < get_viewport().get_visible_rect().size.x / 2 and move_finger == -1:
				move_finger = event.index
				move_start = event.position
			elif look_finger == -1:
				look_finger = event.index
		elif event.index == move_finger:
			move_finger = -1
			move_vec = Vector2.ZERO
		elif event.index == look_finger:
			look_finger = -1
	elif event is InputEventScreenDrag and not ended:
		if event.index == move_finger:
			move_vec = ((event.position - move_start) / STICK).limit_length(1.0)
		elif event.index == look_finger:
			player.rotate_y(-event.relative.x * LOOK)
			camera.rotation.x = clampf(camera.rotation.x - event.relative.y * LOOK, -1.3, 1.3)

func _physics_process(delta: float) -> void:
	time += delta
	if ended:
		return
	var dir := player.transform.basis * Vector3(move_vec.x, 0, move_vec.y)
	player.velocity.x = dir.x * SPEED
	player.velocity.z = dir.z * SPEED
	player.velocity.y = 0.0 if player.is_on_floor() else player.velocity.y - 9.8 * delta
	player.move_and_slide()

	if time > 5.0:
		message.text = ""
	label.text = "Keys: %d / 3" % found
	for key in keys.duplicate():
		key.rotate_y(delta * 2.0)
		if flat(key.position).distance_to(flat(player.position)) < 1.0:
			keys.erase(key)
			key.queue_free()
			found += 1
	if found == 3 and flat(exit_pos).distance_to(flat(player.position)) < CELL + 0.2:
		finish("YOU ESCAPED!")
		return

	if time > 8.0:
		move_granny(delta)
	var distance := flat(granny.position).distance_to(flat(player.position))
	heart.volume_db = clampf(6.0 - distance * 3.0, -40.0, 0.0)
	heart.pitch_scale = clampf(2.0 - distance / 10.0, 1.0, 1.8)
	if distance < 0.8:
		finish("GRANNY CAUGHT YOU!")

func flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)

func move_granny(delta: float) -> void:
	var from := Vector2i(int(granny.position.x / CELL), int(granny.position.z / CELL))
	var to := Vector2i(int(player.position.x / CELL), int(player.position.z / CELL))
	var target := flat(player.position)
	var path := astar.get_point_path(from, to)
	if path.size() > 1:
		target = path[1]
		# Finish centring in the current cell before turning a corner
		var centre := path[0]
		var here := flat(granny.position)
		var along := (path[1] - centre).normalized()
		if absf((here - centre).cross(along)) > 0.1:
			target = centre
	var next := flat(granny.position).move_toward(target, GRANNY_SPEED * delta)
	var look := Vector3(target.x, 0, target.y)
	if granny.position.distance_to(look) > 0.05:
		granny.look_at(look)
	granny.position = Vector3(next.x, absf(sin(time * 7.0)) * 0.05, next.y)

func finish(text: String) -> void:
	ended = true
	end_time = time
	heart.stop()
	message.text = text + "\n\nTap to play again"
