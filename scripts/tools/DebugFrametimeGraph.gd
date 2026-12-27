extends Control

## Lightweight real-time frametime bar graph widget for Debug Playthrough Mode.
## Draws the rolling ring buffer from DebugFrametimeProfiler3D with 60 FPS (16.7ms)
## and 30 FPS (33.3ms) reference lines and severity-coded bars.

var profiler = null
var max_ms_scale: float = 66.7


func _ready() -> void:
	custom_minimum_size = Vector2(270, 68)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.04, 0.05, 0.08, 0.88), true)
	draw_rect(r, Color(0.30, 0.36, 0.46, 0.85), false, 1.0)

	if profiler == null:
		return

	var cap: int = profiler.RING_CAPACITY
	var filled: int = profiler.ring_filled
	var head: int = profiler.ring_head
	var ring: PackedFloat32Array = profiler.ring_frame_ms
	if filled <= 0 or cap <= 0:
		return

	# Horizontal threshold guide lines: 16.67ms (60fps) and 33.33ms (30fps)
	var y60 := size.y - clampf(16.67 / max_ms_scale, 0.0, 1.0) * (size.y - 4.0) - 2.0
	var y30 := size.y - clampf(33.33 / max_ms_scale, 0.0, 1.0) * (size.y - 4.0) - 2.0
	draw_line(Vector2(1.0, y60), Vector2(size.x - 1.0, y60), Color(0.28, 0.82, 0.44, 0.45), 1.0)
	draw_line(Vector2(1.0, y30), Vector2(size.x - 1.0, y30), Color(0.95, 0.62, 0.24, 0.45), 1.0)

	var bar_w := (size.x - 4.0) / float(cap)
	var start_idx := (head - filled + cap) % cap
	for i in range(filled):
		var idx := (start_idx + i) % cap
		var ms := ring[idx]
		var norm := clampf(ms / max_ms_scale, 0.02, 1.0)
		var bh := norm * (size.y - 4.0)
		var bx := 2.0 + float(cap - filled + i) * bar_w
		var by := size.y - 2.0 - bh
		var col := Color(0.32, 0.90, 0.48, 0.92)
		if ms >= profiler.spike_severe_ms:
			col = Color(1.00, 0.24, 0.24, 0.98)
		elif ms >= profiler.spike_warn_ms:
			col = Color(1.00, 0.62, 0.18, 0.95)
		elif ms > 17.5:
			col = Color(0.96, 0.88, 0.30, 0.92)
		draw_rect(Rect2(bx, by, maxf(1.0, bar_w - 0.35), bh), col, true)
