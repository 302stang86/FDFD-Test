extends SceneTree
const PROFILES := preload("res://npc_profiles.gd")
func _initialize():
	call_deferred("run")
func fail(msg: String):
	push_error(msg)
	quit(1)
func run():
	var defaults := PROFILES.defaults()
	if not PROFILES.valid(defaults):
		fail("NPC defaults invalid")
		return
	var bad := defaults.duplicate(true)
	bad[0].variants = [18]
	if PROFILES.valid(bad):
		fail("Combat-style outfit allowed")
		return
	if PROFILES.valid([]) or PROFILES.valid([{"id":"test"}]):
		fail("Invalid profile accepted")
		return
	var arena = load("res://arena.tscn").instantiate()
	root.add_child(arena)
	for frame in range(120):
		await physics_frame
		if arena.crowd != null and not arena.crowd.members.is_empty():
			break
	if arena.crowd == null or arena.crowd.members.is_empty():
		fail("Civilian roster did not spawn")
		return
	var found := {}
	for civilian in arena.crowd.members:
		if not PROFILES.ALLOWED.has(civilian.variant) or civilian.profile.is_empty() or not civilian.body.has_meta("npc_profile") or civilian.model.player.get_animation_list().size() != 7 or arena.bots.has(civilian.body):
			fail("Civilian profile or rig invalid")
			return
		found[civilian.profile.id]=true
	if found.size() < 2:
		fail("Civilian role variation missing")
		return
	var victim = arena.crowd.members[0]
	var old_score: Array = arena.team_hits.duplicate()
	var pos: Vector3 = victim.body.position
	arena.crowd.heard(pos,20)
	if victim.scared <= 0:
		fail("NPC threat response missing")
		return
	arena.crowd.tag(victim.body,pos+Vector3.UP,Vector3.FORWARD,Color.BLUE,pos)
	if arena.team_hits != old_score or arena.crowd.pending.is_empty():
		fail("Civilian tagging affected combat score or respawn")
		return
	print("NPC_PROFILES_OK roles=",found.size()," active=",arena.crowd.members.size())
	quit(0)
