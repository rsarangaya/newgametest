# Adds two real locomotion clips to the wolf (the pack's only moving clip is a 0.3 m/s shuffle): "Trot" (diagonal pairs) and "Gallop" (rotary,
# with a suspension phase and spine flex). Made from scratch with a small 2-bone IK on the existing rig (no downloads); Idle and Walking stay.
# The feet are planted while on the ground: a foot moves back along the body at exactly stride-per-contact-time, so the clip's ground speed is
# S / (duty * cycle). Run, then measure with godot/tests/gaittest.gd (it prints the clip speeds):
#   blender --background --python tools/blender/make_wolf_gait.py -- <wolf.glb in> <wolf.glb out>
import bpy, sys, math
from mathutils import Matrix, Vector, Quaternion

ARGS = sys.argv[sys.argv.index("--") + 1:]
IN, OUT = ARGS[:2]
K = float(ARGS[2]) if len(ARGS) > 2 else 1.0      # leg length against the wolf's (make_boar.py: 0.72): the stride, the lift and the body's bob scale with it
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=IN)
arm = bpy.data.objects["WolfArmature"]
bones = arm.data.bones
pose = arm.pose.bones
rest = {b.name: b.matrix_local.copy() for b in bones}
assert not any(b.use_connect for b in bones)
order = []
def walk(b):
	order.append(b)
	for c in b.children:
		walk(c)
for b in bones:
	if b.parent is None and not b.name.startswith("IK"):
		walk(b)
Y = Vector((0, 1, 0))

# leg: thigh, shin, foot, front?, side (+1 left of the wolf in +y), and its bend direction (+x forward or -x backward)
LEGS = {
	"Bone.014": ("Bone.014", "Bone.015", "Bone.016", True),
	"Bone.017": ("Bone.017", "Bone.018", "Bone.019", True),
	"Bone.008": ("Bone.008", "Bone.009", "Bone.010", False),
	"Bone.011": ("Bone.011", "Bone.012", "Bone.013", False),
}
FOOT_DIR = {}
for k, (t, s, f, front) in LEGS.items():
	FOOT_DIR[f] = (rest[f].to_3x3() @ Vector((0, 1, 0))).normalized()   # a bone points along its own +Y

def rot_about(M, q, pivot):
	T = Matrix.Translation(pivot)
	return T @ q.to_matrix().to_4x4() @ Matrix.Translation(-pivot) @ M

def ry(a):
	return Quaternion(Y, a)

def smooth(u):
	return u * u * (3 - 2 * u)

def leg_target(leg, ph, gait):
	"""the ankle target (armature space) and the foot pitch for a leg at its own phase ph in [0,1)"""
	t, s, f, front = LEGS[leg]
	hip = rest[t].translation
	ank = rest[f].translation
	xc = ank.x if front else hip.x + (ank.x - hip.x) * 0.6
	S, d, H = gait["S"], gait["duty"], gait["lift"]
	if ph < d:                                         # on the ground: straight back along the body, at a steady speed
		x = xc + S * 0.5 - S * (ph / d)
		lift = 0.0
		pitch = 0.0
	else:                                              # swing: lifted, carried forward
		u = (ph - d) / (1.0 - d)
		x = xc - S * 0.5 + S * smooth(u)
		lift = H * math.sin(math.pi * u) ** 0.8
		pitch = -0.5 * math.sin(math.pi * u)
	return Vector((x, ank.y, ank.z + lift)), pitch

def frame_pose(gait, phi):
	Mc = {}
	root = order[0].name
	body = gait["body"](phi)
	body["dz"] *= K
	targets = {}
	for leg in LEGS:
		targets[leg] = leg_target(leg, (phi - gait["phase"][leg]) % 1.0, gait)
	for b in order:
		n = b.name
		if b.parent is None:
			M = rest[n].copy()
		else:
			M = Mc[b.parent.name] @ rest[b.parent.name].inverted() @ rest[n]
		head = M.translation.copy()
		if n == root:
			M = Matrix.Translation(Vector((0, 0, body["dz"]))) @ M
			head = M.translation.copy()
			M = rot_about(M, ry(body["pitch"]), head)
		elif n == "Bone.001":
			M = rot_about(M, ry(body["spine"]), head)
		elif n == "Bone.002":
			M = rot_about(M, ry(body["neck"]), head)
		elif n == "Bone.003":
			M = rot_about(M, ry(body["head"]), head)
		elif n in ("Bone.004", "Bone.005", "Bone.006", "Bone.007"):
			M = rot_about(M, ry(body["tail"]) @ Quaternion((0, 0, 1), body["tail_yaw"]), head)
		elif n in LEGS:                                # thigh: aim at the knee point the 2-bone solution gives
			t, s, f, front = LEGS[n]
			T, pitch = targets[n]
			P0 = M.translation
			l1 = (rest[s].translation - rest[t].translation).length
			l2 = (rest[f].translation - rest[s].translation).length
			D = T - P0
			dist = min(max(D.length, abs(l1 - l2) + 1e-3), (l1 + l2) * 0.999)
			u = D.normalized()
			a = math.acos(max(-1.0, min(1.0, (l1 * l1 + dist * dist - l2 * l2) / (2 * l1 * dist))))
			sgn = -1.0 if front else 1.0
			d01 = (u * math.cos(a) + sgn * Y.cross(u) * math.sin(a)).normalized()
			v01 = M.to_3x3() @ (rest[t].to_3x3().inverted() @ (rest[s].translation - rest[t].translation))
			M = rot_about(M, v01.rotation_difference(d01), P0)
			gait["_stat"].append(dist / (l1 + l2))
		elif any(n == v[1] for v in LEGS.values()):    # shin: aim the foot head at the target
			leg = [k for k, v in LEGS.items() if v[1] == n][0]
			t, s, f, front = LEGS[leg]
			T, pitch = targets[leg]
			v12 = M.to_3x3() @ (rest[s].to_3x3().inverted() @ (rest[f].translation - rest[s].translation))
			M = rot_about(M, v12.rotation_difference((T - M.translation).normalized()), M.translation)
		elif any(n == v[2] for v in LEGS.values()):    # foot: flat on the ground, toe down a little in the swing
			leg = [k for k, v in LEGS.items() if v[2] == n][0]
			T, pitch = targets[leg]
			cur = M.to_3x3() @ Vector((0, 1, 0))
			M = rot_about(M, cur.rotation_difference(ry(pitch) @ FOOT_DIR[n]), M.translation)
		Mc[n] = M
	return Mc

def key_action(name, gait):
	act = bpy.data.actions.new(name)
	act.use_fake_user = True
	arm.animation_data.action = act
	N = gait["frames"]
	gait["_stat"] = []
	for f in range(1, N + 1):                  # N keys: Godot wraps the last back to the first over the one frame left (the clip is N/24 s long)
		phi = (f - 1) / N
		Mc = frame_pose(gait, phi)
		for b in order:
			n = b.name
			if b.parent is None:
				B = rest[n].inverted() @ Mc[n]
			else:
				B = (rest[b.parent.name].inverted() @ rest[n]).inverted() @ Mc[b.parent.name].inverted() @ Mc[n]
			pb = pose[n]
			pb.rotation_mode = 'QUATERNION'
			pb.location = B.translation
			pb.rotation_quaternion = B.to_quaternion()
			pb.keyframe_insert("location", frame=f)
			pb.keyframe_insert("rotation_quaternion", frame=f)
		if f == 3:                                     # check my matrices against Blender's own pose evaluation
			bpy.context.scene.frame_set(f)
			bpy.context.view_layer.update()
			err = max(max(abs(x) for r in (pose[b.name].matrix - Mc[b.name]) for x in r) for b in order)
			print("MATRIX CHECK max error", err)
			assert err < 1e-3
	st = gait["_stat"]
	print(name, "frames", N, "length %.3f s" % (N / 24.0), "max leg extension %.3f of full" % max(st))
	ground = gait["S"] * 0.179 / (gait["duty"] * N / 24.0)
	print(name, "ground speed (stride 0.179 m per unit): %.2f m/s, stride per cycle %.2f m" % (ground, ground * N / 24.0))

# ---------------- the two gaits (units: the armature's own; 1 unit = 0.179 m in the game) ----------------
def trot_body(phi):
	return {"dz": -0.46 + 0.07 * math.cos(4 * math.pi * (phi - 0.275)), "pitch": 0.02 * math.sin(4 * math.pi * phi),
			"spine": 0.02 * math.sin(2 * math.pi * phi), "neck": -0.04 * math.cos(4 * math.pi * (phi - 0.275)), "head": 0.02 * math.cos(4 * math.pi * (phi - 0.275)),
			"tail": -0.12 + 0.05 * math.sin(4 * math.pi * phi), "tail_yaw": 0.12 * math.sin(2 * math.pi * phi)}

def gallop_body(phi):
	return {"dz": -0.70 + 0.16 * math.cos(2 * math.pi * (phi - 0.30)), "pitch": 0.10 * math.sin(2 * math.pi * (phi - 0.05)),
			"spine": -0.16 * math.cos(2 * math.pi * (phi - 0.30)), "neck": 0.10 * math.cos(2 * math.pi * (phi - 0.30)), "head": -0.06 * math.sin(2 * math.pi * phi),
			"tail": -0.25 + 0.08 * math.sin(2 * math.pi * (phi - 0.2)), "tail_yaw": 0.10 * math.sin(2 * math.pi * phi)}

# Bone.014/Bone.008 are one side, Bone.017/Bone.011 the other; diagonal pairs are (014, 011) and (017, 008) by their y positions
side = {k: rest[LEGS[k][0]].translation.y for k in LEGS}
fl, fr = sorted([k for k in LEGS if LEGS[k][3]], key=lambda k: side[k])
bl, br = sorted([k for k in LEGS if not LEGS[k][3]], key=lambda k: side[k])
TROT = {"frames": 16, "S": 2.0, "duty": 0.55, "lift": 0.55, "body": trot_body,
		"phase": {fl: 0.0, br: 0.0, fr: 0.5, bl: 0.5}}
GALLOP = {"frames": 10, "S": 2.4, "duty": 0.33, "lift": 0.75, "body": gallop_body,
		"phase": {bl: 0.0, br: 0.10, fl: 0.47, fr: 0.57}}

for _g in (TROT, GALLOP):
	_g["S"] *= K
	_g["lift"] *= K
arm.animation_data_create()
key_action("WolfArmature|WolfArmature|Trot", TROT)
key_action("WolfArmature|WolfArmature|Gallop", GALLOP)
arm.animation_data.action = None
for p in pose:
	p.location = (0, 0, 0)
	p.rotation_quaternion = (1, 0, 0, 0)
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_animations=True, export_animation_mode='ACTIONS', export_skins=True, export_yup=True)
print("clips", [a.name for a in bpy.data.actions])
