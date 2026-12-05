extends Control
var arena: Node3D
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
func map_point(p: Vector3) -> Vector2:
	return size * 0.5 + Vector2(p.x, p.z) * (minf(size.x,size.y) * 0.44 / maxf(1.0, arena.arena_edge))
func _draw() -> void:
	if not is_instance_valid(arena) or not is_instance_valid(arena.player):
		return
	draw_rect(Rect2(Vector2.ZERO,size),Color(0.05,0.09,0.13,0.72))
	draw_rect(Rect2(Vector2.ZERO,size),Color(0.6,0.75,0.85,0.7),false,1.0)
	var outline: PackedVector2Array = arena.active_outline
	if outline.size() > 2:
		for i in outline.size():
			var p := outline[i]
			var q := outline[(i+1)%outline.size()]
			draw_line(map_point(Vector3(p.x,0,p.y)),map_point(Vector3(q.x,0,q.y)),Color(0.6,0.7,0.8),1.5)
	var player: CharacterBody3D = arena.player
	var p := map_point(player.position)
	var f := -player.global_basis.z
	var heading := Vector2(f.x,f.z).normalized()
	draw_colored_polygon(PackedVector2Array([p+heading*7.0,p-heading*4.0+heading.orthogonal()*4.0,p-heading*4.0-heading.orthogonal()*4.0]),Color.WHITE)
	for bot in arena.bots:
		if is_instance_valid(bot) and int(bot.get_meta("team",1)) == 0 and bot.collision_layer != 0:
			draw_circle(map_point(bot.position),3.0,Color("#329aff"))
	draw_string(ThemeDB.fallback_font,Vector2(size.x*0.5-4,12),"N",HORIZONTAL_ALIGNMENT_LEFT,-1,11,Color.WHITE)
