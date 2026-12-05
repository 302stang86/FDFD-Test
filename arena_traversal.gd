extends RefCounted

const GRAVITY := 12.0
const STEP_HEIGHT := 0.36
const JUMP_SPEED := 5.5
const JUMP_TRAVEL_SPEED := 4.65

# Sweep the full capsule up, forward, and down before stepping onto a surface.
static func step_up(body: CharacterBody3D, delta: float) -> bool:
	if delta <= 0.0 or not body.is_on_floor() or body.velocity.y > 0.0:
		return false
	var motion := Vector3(body.velocity.x, 0.0, body.velocity.z) * delta
	if motion.is_zero_approx():
		return false
	var start := body.global_transform
	var hit := KinematicCollision3D.new()
	if not body.test_move(start, motion, hit) or not hit.get_collider() is StaticBody3D:
		return false
	if hit.get_angle(0, Vector3.UP) <= body.floor_max_angle:
		return false
	var rise := Vector3.UP * STEP_HEIGHT
	if body.test_move(start, rise):
		return false
	var raised := start.translated(rise)
	var landing_probe := motion + motion.normalized() * 0.28
	if body.test_move(raised, landing_probe):
		return false
	if not body.test_move(raised.translated(landing_probe), -rise, hit) or hit.get_angle(0, Vector3.UP) > body.floor_max_angle:
		return false
	var height := STEP_HEIGHT + hit.get_travel().y
	if height <= body.safe_margin:
		return false
	var lift := Vector3.UP * (height + body.safe_margin * 2.0)
	# Confirm the actual lift and next horizontal step are clear, not just the raised probe.
	if body.test_move(start, lift) or body.test_move(start.translated(lift), motion):
		return false
	body.global_position += lift
	return true

# Test the same jump arc that the bot will use, including headroom and landing.
static func can_jump(body: CharacterBody3D, direction: Vector3) -> bool:
	var start := body.global_transform
	var obstacle := KinematicCollision3D.new()
	var approach := direction * 1.6
	if not body.test_move(start, approach, obstacle) or not obstacle.get_collider() is StaticBody3D:
		return false
	if obstacle.get_angle(0, Vector3.UP) <= body.floor_max_angle:
		return false
	if not body.test_move(start.translated(Vector3.UP * STEP_HEIGHT), approach):
		return false
	var current := start
	var hit := KinematicCollision3D.new()
	const SAMPLE_TIME := 0.06
	for index in range(1, 17):
		var time := SAMPLE_TIME * index
		var height := JUMP_SPEED * time - 0.5 * GRAVITY * time * (time + 1.0 / 60.0)
		var next := start.translated(direction * (JUMP_TRAVEL_SPEED * time) + Vector3.UP * height)
		if body.test_move(current, next.origin - current.origin, hit):
			return time > JUMP_SPEED / GRAVITY and hit.get_angle(0, Vector3.UP) <= body.floor_max_angle and hit.get_collider() is StaticBody3D
		current = next
	return false
