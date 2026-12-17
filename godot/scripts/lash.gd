extends RefCounted
# The whip's lash: a thin tube of N points drawn in one mesh (with its ink outline as the toon material's second pass), made each frame
# by character.gd from the handle's tip (the whip model's ferrule). Two ways of moving it, blended:
#  - at rest it is a rope: verlet points, the first two pinned to the handle (so it leaves along the handle and then hangs), fixed
#    segment lengths (it cannot stretch), kept above the ground and outside the body, trailing a little when the hand moves;
#  - in a lash (player.gd's whip swings) it is a pose made of tangent angles: the heading of each segment is the aim turned by the
#    swing (a sideways sweep, or the overhead's drop), each point a moment later than the one before it (a travelling wave), and each
#    segment bends down by how little it has been unfurled yet (a curl). Segment lengths grow with the unfurling, so at the hit the
#    whole lash is out straight at its full length and then curls back.
# The lash never has a point further than its length from the one before, never goes below the ground and never comes back NaN.

const Toon := preload("res://scripts/toon.gd")

const N := 15                          # points along the lash
const REST_LEN := 1.25                 # m, hanging
const MAX_LEN := 4.8                   # m, the longest the lash can ever be (reach 4.2 plus a hand held back, and the cracker)
const R0 := 0.024                      # radius at the handle, hanging, m (a lash in play is thicker: R0_LASH)
const R0_LASH := 0.038
const R1 := 0.011                      # radius at the tip
const STREAK_T := 0.15                 # s the motion streak lasts
const CRACKER := 0.15                  # m of fray past the tip
const BODY_R := 0.24                   # the body's cylinder the lash stays out of
const GRAV := 18.0
const CURL := 0.55                     # rad of bend per segment when not unfurled at all
const SWEEP := 0.8                     # rad each side of the aim the sideways lashes start and end
const HOLD := 0.05                     # s the lash stays out straight after the hit

var mi: MeshInstance3D
var im: ArrayMesh
var p := PackedVector3Array()          # the rope, world
var q := PackedVector3Array()
var shown := PackedVector3Array()      # what is drawn, world
var primed := false
var drawn := PackedVector3Array()         # what the mesh was last built from (a lash that has not moved is not rebuilt)
var drawn_key := 0.0
var gnd := PackedFloat32Array()         # the floor under each rope point, from the last rope step (the hanging lash is drawn where the rope is)
var w := 0.0                           # 0..1: how much the lash pose has the lash
var last_st := {}                      # the lash being posed (kept while it fades back into the rope)
var last_t := 0.0
var base_col := Color(0.55, 0.36, 0.2)
var tip_col := Color(0.8, 0.7, 0.5)
var t_clock := 0.0
var hidden := true
var streak: MeshInstance3D                  # a fading ribbon behind the outer half of the lash while it is thrown (one more draw, only then)
var st_pts: Array = []                 # the outer half's positions of the last frames (world), newest last
var st_age: Array = []

func setup(parent: Node) -> void:
	im = ArrayMesh.new()
	mi = MeshInstance3D.new()
	mi.mesh = im
	mi.top_level = true
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = Toon.mat(Color.WHITE, false, {"use_vcol": true, "rim": 0.25, "width": 1.0})
	mi.visible = false
	parent.add_child(mi)
	streak = MeshInstance3D.new()
	streak.top_level = true
	streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.vertex_color_use_as_albedo = true
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	streak.material_override = sm
	streak.mesh = ArrayMesh.new()
	streak.visible = false
	parent.add_child(streak)
	p.resize(N)
	q.resize(N)
	shown.resize(N)
	gnd.resize(N)
	gnd.fill(-100.0)

func set_colors(lash: Color) -> void:
	base_col = lash
	tip_col = lash.lightened(0.45)

func show_it(on: bool) -> void:
	hidden = not on
	mi.visible = on
	if not on:
		primed = false                  # the next time it shows it starts hanging from the handle again
		w = 0.0
		st_pts.clear()
		st_age.clear()
		streak.visible = false

# the drawn points (world), the length along them, and the point the cracker ends on
func points() -> PackedVector3Array:
	return shown

func length() -> float:
	var s := 0.0
	for i in N - 1:
		s += shown[i].distance_to(shown[i + 1])
	return s

func tip() -> Vector3:
	return shown[N - 1]

# one frame. root: the handle's tip (world), hdir: the way the handle points, ground: Callable(x, z) -> the floor's height there,
# body: the feet (the body's axis goes up from there), st: the lash being made ({} when none): t (s since it began), kind (0 right to
# left, 1 left to right, 2 overhead), hit_at, dur, pt (the point it goes for), cap (the longest it may get), fwd (fallback aim)
func step(dt: float, root: Vector3, hdir: Vector3, ground: Callable, body: Vector3, st: Dictionary) -> void:
	dt = clampf(dt, 0.0, 0.05)
	t_clock += dt
	if not primed:
		_prime(root, hdir)
	_rope(dt, root, hdir, ground, body)
	var on := not st.is_empty()
	if on:
		last_st = st
		last_t = float(st.t)
	w = move_toward(w, 1.0 if on else 0.0, dt / (0.05 if on else 0.2))
	if w > 0.001 and not last_st.is_empty():
		var kin := _pose(root, last_st, last_t if on else float(last_st.dur))
		for i in N:
			shown[i] = p[i].lerp(kin[i], w)
			if i >= 2:
				shown[i] = _out_of_body(shown[i], body)      # also while it fades back into the rope
	else:
		for i in N:
			shown[i] = p[i]
	shown[0] = root
	if w < 0.01:                         # hanging: no segment longer than its length (the clamps above can only push points apart)
		var sg := REST_LEN / float(N - 1) * 1.02
		for i in range(1, N):
			var dd := shown[i] - shown[i - 1]
			var ll := dd.length()
			if ll > sg:
				shown[i] = shown[i - 1] + dd / ll * sg
	var hang := w < 0.001
	for i in N:                          # never under the floor
		var g: float = gnd[i] if hang else ground.call(shown[i].x, shown[i].z) + 0.02
		if shown[i].y < g:
			shown[i].y = g
	_draw(root)
	_streak(dt, on)

# hanging from the handle, straight along it and then down (the first frame, and after it was hidden)
static func _hang_dir(hdir: Vector3) -> Vector3:
	# the way the lash leaves the handle: the handle's direction with its upward part mostly taken out and a lean down (a lash does not stand up from a hand
	# that swings, it falls from it)
	var h := hdir
	if h.y > 0.0:
		h.y *= 0.2
	return (h + Vector3.DOWN * 0.35).normalized()

func _prime(root: Vector3, hdir: Vector3) -> void:
	hdir = _hang_dir(hdir)
	var seg := REST_LEN / float(N - 1)
	var pos := root
	var d := hdir
	for i in N:
		p[i] = pos
		q[i] = pos
		pos += d * seg
		d = (d + Vector3.DOWN * 0.5).normalized()
	primed = true

func _out_of_body(a: Vector3, body: Vector3) -> Vector3:
	if a.y < body.y - 0.1 or a.y > body.y + 1.85:
		return a
	var dx := a.x - body.x
	var dz := a.z - body.z
	var d := sqrt(dx * dx + dz * dz)
	if d >= BODY_R:
		return a
	if d < 0.001:
		dx = 0.0
		dz = 1.0
		d = 1.0
	return Vector3(body.x + dx / d * BODY_R, a.y, body.z + dz / d * BODY_R)

func _rope(dt: float, root: Vector3, hdir: Vector3, ground: Callable, body: Vector3) -> void:
	var seg := REST_LEN / float(N - 1)
	hdir = _hang_dir(hdir)
	if p[0].distance_to(root) > 1.0:                           # the hand jumped (a respawn, a door): hang from it again
		_prime(root, hdir)
	var steps := clampi(ceili(dt / 0.012), 1, 4)
	var h := dt / float(steps)
	for s in steps:
		p[0] = root
		p[1] = root + hdir * seg
		for i in range(2, N):
			var v := (p[i] - q[i]) * 0.97
			q[i] = p[i]
			p[i] += v + Vector3.DOWN * GRAV * h * h
		for it in 3:
			for i in range(1, N - 1):
				var d := p[i + 1] - p[i]
				var l := d.length()
				if l < 0.0001:
					continue
				var diff := (l - seg) / l
				if i == 1:
					p[i + 1] -= d * diff                       # the second point is pinned
				else:
					p[i] += d * diff * 0.5
					p[i + 1] -= d * diff * 0.5
			p[0] = root
			p[1] = root + hdir * seg
		for i in range(2, N):                                      # and the last word, one point at a time from the hand: each on the sphere of one segment
			var prev := p[i - 1]                                    # around the one before (no stretch), then moved by the clamps while staying on it
			var dd := p[i] - prev                                   # (turned, not squashed: a clamp never shortens a segment)
			if dd.length() < 0.0001:
				dd = Vector3.DOWN
			var c := prev + dd.normalized() * seg
			var o := _out_of_body(c, body)
			if o != c:                                              # out of the body: sideways, and the height follows so the length stays
				var hx := o.x - prev.x
				var hz := o.z - prev.z
				var hl := sqrt(hx * hx + hz * hz)
				if hl >= seg:
					c = Vector3(prev.x + hx / hl * seg, prev.y, prev.z + hz / hl * seg)
				else:
					var dy := sqrt(seg * seg - hl * hl)
					c = Vector3(o.x, prev.y + (dy if c.y >= prev.y else -dy), o.z)
			var g: float = ground.call(c.x, c.z) + 0.02
			gnd[i] = g
			var cy := root.y + 0.1                                  # never up past the hand (it trails, it does not stand), never under the floor
			var yl := c.y
			var on_floor := false
			if yl > cy:
				yl = cy
			if yl < g:
				yl = g
				on_floor = true
			if yl != c.y:
				var dy := clampf(yl - prev.y, -seg, seg)
				var hx := c.x - prev.x
				var hz := c.z - prev.z
				var hl := sqrt(hx * hx + hz * hz)
				if hl < 0.0001:
					hx = 1.0
					hz = 0.0
					hl = 1.0
				var r := sqrt(maxf(seg * seg - dy * dy, 0.0))
				c = Vector3(prev.x + hx / hl * r, prev.y + dy, prev.z + hz / hl * r)
				if on_floor:
					p[i] = c
					var vh := (p[i] - q[i]) * Vector3(0.7, 0, 0.7)    # lying on the floor: it drags
					q[i] = p[i] - vh
				else:
					q[i].y = maxf(q[i].y, c.y)
			p[i] = c
		if not is_finite(p[N - 1].x + p[N - 1].y + p[N - 1].z + p[N / 2].y):       # a NaN runs down the rope: the two checks see it
			_prime(root, hdir)
			return

static func _ss(x: float) -> float:
	var t := clampf(x, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

# how much of the lash is unfurled `t` seconds into the lash (0..1): out by tc, out straight a moment, then back
static func _ext(t: float, tc: float, dur: float, hit_at: float) -> float:
	if t <= 0.0:
		return 0.0
	if t < tc:
		var u := 1.0 - t / tc
		return 1.0 - u * u * u
	var back := t - tc - HOLD
	if back <= 0.0:
		return 1.0
	var ret := maxf((dur - hit_at) * 0.9, 0.12)
	return 1.0 - 0.85 * _ss(back / ret)

# the lash pose at `lt` seconds into the swing
func _pose(root: Vector3, st: Dictionary, lt: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(N)
	var to: Vector3 = (st.pt as Vector3) - root
	var tl := maxf(to.length(), 0.01)
	var full := clampf(tl, 1.4, minf(float(st.cap), MAX_LEN - CRACKER))
	var dh := Vector3(to.x, 0, to.z)
	if dh.length() < 0.05:
		dh = st.fwd
	dh = dh.normalized()
	var aim_pitch := asin(clampf(to.y / tl, -0.85, 0.85))
	var kind := int(st.kind)
	var hit_at := float(st.hit_at)
	var dur := float(st.dur)
	var lag := 0.10 if kind < 2 else 0.14
	var tc := maxf(hit_at - lag, 0.05)                 # when the tip is out and on the aim line
	var wd := maxf(hit_at * 0.8, 0.1)                  # how long the swing's turn takes either side
	var seg_rest := REST_LEN / float(N - 1)
	var seg_full := full / float(N - 1)
	var pos := root
	var curl := 0.0
	out[0] = root
	for j in range(1, N):
		var s := float(j - 1) / float(N - 2)
		var t := lt - lag * s
		var e := _ext(t, tc, dur, hit_at)
		var yaw := 0.0
		var pit := 0.0
		if kind < 2:
			var side := 1.0 if kind == 0 else -1.0          # 0 sweeps from the right to the left (a turn to the left is positive)
			yaw = side * SWEEP * (2.0 * _ss((t - (tc - wd)) / (2.0 * wd)) - 1.0)
		else:
			pit = 1.45 * (1.0 - _ss((t - (tc - wd)) / wd)) - 0.18 * _ss((t - tc - HOLD) / (0.5 * wd))
		curl += CURL * (1.0 - e)
		var pp := aim_pitch + pit - curl
		var dir := Basis(Vector3.UP, yaw) * (dh * cos(pp) + Vector3.UP * sin(pp))
		pos += dir * lerpf(seg_rest, seg_full, e)
		out[j] = pos
	# at the moment it is out the tip is on the aim point (a turn of the whole lash about the hand, and a little longer or shorter),
	# whatever the wave shape and the sway did to it; the drop of the overhead comes after
	var wc := _ext(lt - lag, tc, dur, hit_at)
	wc *= wc
	var v: Vector3 = out[N - 1] - root
	var dl := minf(to.length(), MAX_LEN - CRACKER - 0.05)
	if wc > 0.001 and v.length() > 0.05 and dl > 0.3:
		var path := 0.0
		for j in range(1, N):
			path += out[j].distance_to(out[j - 1])
		var kk := clampf(dl / v.length(), 0.6, minf(1.25, (MAX_LEN - CRACKER - 0.02) / maxf(path, 0.01)))
		var rot := Quaternion(v.normalized(), to.normalized())
		var qq := Quaternion.IDENTITY.slerp(rot, wc)
		var sc := lerpf(1.0, kk, wc)
		for j in range(1, N):
			out[j] = root + (qq * (out[j] - root)) * sc
	return out

# the tube, in one surface: 4 sides, thick at the handle and thinner at the tip, then a short fray (the cracker) in a pale colour. A
# lash in play is thicker than a hanging one, and never thinner on the screen than a few pixels however far away the camera is.
func _draw(root: Vector3) -> void:
	mi.global_position = root
	var key := w * 7.0 + root.x * 0.1 + root.z * 0.01 + root.y
	if drawn.size() == N and key == drawn_key and mi.visible:
		var same := true
		for i in N:
			if shown[i].distance_squared_to(drawn[i]) > 0.000004:
				same = false
				break
		if same:
			return
	drawn = shown.duplicate()
	drawn_key = key
	var cam := mi.get_viewport().get_camera_3d() if mi.is_inside_tree() else null
	var mr := 0.0
	if cam != null:
		mr = minf(cam.global_position.distance_to(shown[N / 2]) * 0.0035, 0.035)
	var r0 := lerpf(R0, R0_LASH, w)
	var pts := PackedVector3Array()
	var rad := PackedFloat32Array()
	var col := PackedColorArray()
	for i in N:
		pts.append(shown[i] - root)
		rad.append(maxf(lerpf(r0, R1, pow(float(i) / float(N - 1), 0.75)), mr))
		col.append(base_col.lerp(tip_col, smoothstep(0.55, 1.0, float(i) / float(N - 1)) * 0.6))
	var td := (shown[N - 1] - shown[N - 2]).normalized()
	var flick := Vector3(sin(t_clock * 31.0), 0.0, cos(t_clock * 27.0)) * 0.02
	pts.append(shown[N - 1] - root + td * CRACKER * 0.5 + flick)
	rad.append(maxf(0.0045, mr * 0.6))
	col.append(tip_col.lightened(0.2))
	pts.append(shown[N - 1] - root + td * CRACKER + flick * 2.0)
	rad.append(maxf(0.002, mr * 0.3))
	col.append(tip_col.lightened(0.35))
	build_tube(im, pts, rad, col, 0.2)

# the motion streak: the outer half's last positions as a ribbon fading over STREAK_T, while it is thrown (and a moment after); nothing at rest
func _streak(dt: float, on: bool) -> void:
	for i in st_age.size():
		st_age[i] = float(st_age[i]) + dt
	while st_age.size() > 0 and float(st_age[0]) > STREAK_T:
		st_age.remove_at(0)
		st_pts.remove_at(0)
	if on and w > 0.3 and st_pts.size() < 12:
		st_pts.append(shown.slice(N / 2))
		st_age.append(0.0)
	var n := st_pts.size()
	if n < 2:
		streak.visible = false
		return
	var m: int = N - N / 2
	var vs := PackedVector3Array()
	var cs := PackedColorArray()
	vs.resize(n * m)
	cs.resize(n * m)
	var c := tip_col.lightened(0.35)
	for s in n:
		var a: float = 1.0 - float(st_age[s]) / STREAK_T
		var pp: PackedVector3Array = st_pts[s]
		for j in m:
			vs[s * m + j] = pp[j]
			cs[s * m + j] = Color(c.r, c.g, c.b, 0.5 * a * a * (0.35 + 0.65 * float(j) / float(m - 1)))
	var idx := PackedInt32Array()
	for s in n - 1:
		for j in m - 1:
			var A := s * m + j
			var B := s * m + j + 1
			var C := (s + 1) * m + j
			var D := (s + 1) * m + j + 1
			idx.append_array(PackedInt32Array([A, B, C, B, D, C]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_COLOR] = cs
	arr[Mesh.ARRAY_INDEX] = idx
	var sm := streak.mesh as ArrayMesh
	sm.clear_surfaces()
	sm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	streak.visible = true

# the triangles of a tube of n rings, made once for each n
static var idx_cache := {}
static func _idx(n: int) -> PackedInt32Array:
	if idx_cache.has(n):
		return idx_cache[n]
	var idx := PackedInt32Array()
	idx.resize((n - 1) * 24)
	var w := 0
	for i in n - 1:
		for k in 4:
			var A := i * 4 + k
			var C := i * 4 + (k + 1) % 4
			var B := (i + 1) * 4 + (k + 1) % 4
			var D := (i + 1) * 4 + k
			idx[w] = A
			idx[w + 1] = B
			idx[w + 2] = C
			idx[w + 3] = A
			idx[w + 4] = D
			idx[w + 5] = B
			w += 6
	idx_cache[n] = idx
	return idx

# a four-sided tube through `pts` (the mesh's own space), a radius and a colour for each point, as one indexed triangle surface with normals
# (packed arrays and one surface per call: the old per-vertex ImmediateMesh calls cost about 0.4 ms a frame)
static func build_tube(m: ArrayMesh, pts: PackedVector3Array, rad: PackedFloat32Array, col: PackedColorArray, braid := 0.0, clear := true) -> void:
	if clear:
		m.clear_surfaces()
	var n := pts.size()
	if n < 2:
		return
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var cs := PackedColorArray()
	vs.resize(n * 4)
	ns.resize(n * 4)
	cs.resize(n * 4)
	var u := Vector3.UP
	var tprev := Vector3.FORWARD
	for i in n:
		var t: Vector3
		if i == 0:
			t = pts[1] - pts[0]
		elif i == n - 1:
			t = pts[i] - pts[i - 1]
		else:
			t = pts[i + 1] - pts[i - 1]
		t = t.normalized() if t.length() > 0.0001 else tprev
		tprev = t
		if i == 0 or absf(u.dot(t)) > 0.97:
			u = Vector3.UP if absf(t.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
		u = (u - t * u.dot(t)).normalized()                   # carried along the tube so the sides do not twist
		var v := t.cross(u)
		for k in 4:
			var sh := 1.0 + (braid if (i + k) % 2 == 0 else -braid)            # light and dark strands: a braid
			var c := Color(col[i].r * sh, col[i].g * sh, col[i].b * sh, 0.0)
			var nrm: Vector3 = (u + v) * 0.70710678 if k == 0 else ((v - u) * 0.70710678 if k == 1 else ((-u - v) * 0.70710678 if k == 2 else (u - v) * 0.70710678))
			vs[i * 4 + k] = pts[i] + nrm * rad[i]
			ns[i * 4 + k] = nrm
			cs[i * 4 + k] = c
	var idx: PackedInt32Array = _idx(n)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_COLOR] = cs
	arr[Mesh.ARRAY_INDEX] = idx
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)

# a coil of whip for the hip while the weapon is sheathed: three loops hanging in a vertical plane flat against the hip (the axis is X, the
# loops a little apart so the middle is see-through), the handle tucked in beside it. In the hips bone's space (see character.gd COIL_AT).
static func coil_mesh(col: Color, handle: Color = Color(0.42, 0.27, 0.15)) -> ArrayMesh:
	var m := ArrayMesh.new()
	var pts := PackedVector3Array()
	var rad := PackedFloat32Array()
	var cols := PackedColorArray()
	var steps := 36
	for i in steps + 1:
		var k := float(i) / float(steps)
		var a := k * TAU * 3.0
		var r := 0.12 - 0.065 * k                                 # a spiral: seen from the side the three loops sit one inside the other, the middle open
		pts.append(Vector3((k - 0.5) * 0.045, cos(a) * r, sin(a) * r))
		rad.append(0.0125)
		cols.append(col)
	build_tube(m, pts, rad, cols, 0.2)
	var hp := PackedVector3Array([Vector3(0.0, -0.1, 0.0), Vector3(0.0, -0.2, 0.01), Vector3(0.0, -0.3, 0.015)])    # the handle hangs below the coil
	var hr := PackedFloat32Array([0.017, 0.019, 0.022])
	var hc := PackedColorArray([handle, handle.darkened(0.25), Color(0.85, 0.7, 0.3)])
	build_tube(m, hp, hr, hc, 0.15, false)
	return m
