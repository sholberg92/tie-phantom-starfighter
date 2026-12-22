class_name GameConfig
extends RefCounted

enum CameraMode {
	COCKPIT = 0,
	CHASE = 1,
	ORBIT = 2,
}

enum FireMode {
	ALTERNATING = 0,
	LINKED = 1,
	SALVO = 2,
}

enum TargetKind {
	DRONE = 0,
	FIGHTER = 1,
	TURRET = 2,
	RING = 3,
}

const TIE_MODEL_PATH := "res://assets/models/star_wars_tieph_phantom.glb"
const STAR_DESTROYER_MODEL_PATH := "res://assets/models/star_destroyer.glb"

## Verified GLB coordinates for star_wars_tieph_phantom.glb after rotating 180 deg around Y (forward = -Z)
const COCKPIT_EYE_LOCAL := Vector3(0.0, 0.25, -0.12)
const FRONT_GLASS_Z := -1.373
const DASH_SCREEN_CENTER := Vector3(0.0, -0.02, -0.685)

## 5 Verified Laser Cannon Muzzle Positions in TiePhantom local space (3 tri-wing + 2 chin)
const CANNON_MUZZLES: Array[Vector3] = [
	Vector3(0.0, 2.626, -6.634),      # 0: Top Wingtip
	Vector3(-2.274, -1.313, -6.634),  # 1: Port Lower Wingtip
	Vector3(2.274, -1.313, -6.634),   # 2: Starboard Lower Wingtip
	Vector3(-0.349, -0.845, -1.229),  # 3: Port Chin Cannon
	Vector3(0.349, -0.845, -1.229),   # 4: Starboard Chin Cannon
]

const CANNON_LABELS: Array[String] = [
	"TOP",
	"PORT",
	"STBD",
	"CHIN-L",
	"CHIN-R",
]

## 3 Verified Aft Ion Engine Glow Ports in TiePhantom local space
const ENGINE_PORTS: Array[Vector3] = [
	Vector3(0.0, -1.345, 4.825),      # Bottom Engine
	Vector3(-1.166, 0.672, 4.825),    # Port Upper Engine
	Vector3(1.166, 0.672, 4.825),     # Starboard Upper Engine
]

const CAMERA_MODE_NAMES: Array[String] = [
	"COCKPIT",
	"3RD PERSON",
	"ORBIT",
]

const FIRE_MODE_NAMES: Array[String] = [
	"ALTERNATING",
	"TRI-WING LINKED",
	"5-CANNON SALVO",
]
