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

enum PlayerMode {
	FLIGHT = 0,
	LANDED = 1,
	BOARDING_EXIT = 2,
	ON_FOOT = 3,
	BOARDING_ENTER = 4,
}

const TIE_MODEL_PATH := "res://assets/models/star_wars_tieph_phantom.glb"
const STAR_DESTROYER_MODEL_PATH := "res://assets/models/star_destroyer.glb"

## Verified GLB coordinates for star_wars_tieph_phantom.glb after rotating 180 deg around Y (forward = -Z)
## Positioned slightly aft inside the canopy so all 3 forward-swept wingtips & cannon booms frame the view cleanly.
const COCKPIT_EYE_LOCAL := Vector3(0.0, 0.24, 0.04)
const COCKPIT_BASE_FOV := 82.0
const FRONT_GLASS_Z := -1.373
const DASH_SCREEN_CENTER := Vector3(0.0, -0.02, -0.685)

## Landing skid contact height in ship local space when landing gear is fully deployed
const SHIP_GEAR_GROUND_OFFSET := 2.55
const SHIP_HATCH_LOCAL_TOP := Vector3(0.0, -0.78, -0.10)
const SHIP_HATCH_LOCAL_BOTTOM := Vector3(0.0, -2.50, -0.10)

## Imperial Orbital Hangar Station placement (visible ahead-right from launch corridor)
const STATION_POS := Vector3(340.0, 12.0, -275.0)
const STATION_ROT_DEG := Vector3(0.0, -48.0, 0.0)
const HANGAR_SIZE := Vector3(48.0, 26.0, 96.0)
## Hangar deck floor Y and Pad 01 center in SpaceStation local coordinates
const HANGAR_DECK_LOCAL_Y := -11.0
const LANDING_PAD_LOCAL := Vector3(0.0, -11.0, -14.0)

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
