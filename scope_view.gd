extends Control
# Full-screen telescopic sight, shown while aiming one of the two scoped markers.

var quiet := false # the scout marker has a wider, lighter reticle

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func show_for(scout: bool) -> void:
	if visible and quiet == scout:
		return
	quiet = scout
	visible = true
	queue_redraw()

func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * (0.49 if quiet else 0.46)
	# Blacken everything outside the lens with one very thick ring.
	var reach := center.length() + 4.0
	draw_arc(center, (radius + reach) * 0.5, 0.0, TAU, 128, Color.BLACK, reach - radius)
	# Soft shading toward the rim, then the metal edge.
	for step in range(10):
		draw_arc(center, radius - step * radius * 0.012, 0.0, TAU, 128, Color(0, 0, 0, 0.55 * (1.0 - step / 10.0)), radius * 0.013, true)
	draw_arc(center, radius, 0.0, TAU, 128, Color("#101213"), 6.0, true)
	draw_arc(center, radius - 5.0, 0.0, TAU, 128, Color(0.5, 0.6, 0.65, 0.35), 1.5, true)
	var ink := Color(0.04, 0.05, 0.05, 0.95)
	var gap := radius * 0.025
	for axis: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		# Fine hairline near the middle, heavy post toward the rim.
		if quiet and axis == Vector2.UP:
			continue
		draw_line(center + axis * gap, center + axis * radius * 0.42, ink, 1.5, true)
		draw_line(center + axis * radius * 0.42, center + axis * radius, ink, 5.0 if quiet else 6.0, true)
		if not quiet:
			for mark in range(1, 5):
				draw_circle(center + axis * radius * 0.08 * mark, 2.4, ink)
	if quiet:
		for mark in range(1, 4):
			var drop := center + Vector2(0, radius * 0.09 * mark)
			var half := radius * (0.035 - 0.007 * mark)
			draw_line(drop - Vector2(half, 0), drop + Vector2(half, 0), ink, 1.5, true)
	draw_circle(center, 2.6, Color("#7dff8a") if quiet else Color("#ff3030"))
