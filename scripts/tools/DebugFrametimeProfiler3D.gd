extends RefCounted

## High-precision frametime spike profiler & session telemetry logger for Debug Playthrough Mode.
## Measures exact wall-clock frame-to-frame ms via Time.get_ticks_usec(), splits CPU process,
## physics, navigation, and GPU/wait time via Performance monitors, attributes likely spike causes,
## and streams every spike immediately to JSONL + Markdown summary inside tools/debug_playthrough/.

const RING_CAPACITY := 180
const MAX_RECENT_SPIKES := 32

var spike_warn_ms: float = 40.0
var spike_severe_ms: float = 70.0
var spike_freeze_ms: float = 140.0

var session_dir: String = ""
var spikes_log_path: String = ""
var summary_md_path: String = ""

var _last_tick_usec: int = 0
var _frame_count: int = 0
var _region_grace_timer: float = 2.0
var _last_summary_flush_t: float = 0.0
var _last_jsonl_flush_t: float = 0.0
var _last_spike_log_t: float = -10.0
var _session_elapsed: float = 0.0
var _pending_jsonl_lines: PackedStringArray = PackedStringArray()
var suppressed_spikes: int = 0

# Ring buffer of recent frames for live HUD graph & percentiles
var ring_frame_ms: PackedFloat32Array = PackedFloat32Array()
var ring_process_ms: PackedFloat32Array = PackedFloat32Array()
var ring_physics_ms: PackedFloat32Array = PackedFloat32Array()
var ring_head: int = 0
var ring_filled: int = 0

# Previous frame counters for delta attribution
var _prev_nodes: int = 0
var _prev_orphans: int = 0
var _prev_draw_calls: int = 0
var _prev_primitives: int = 0
var _prev_vram_mb: float = 0.0
var _prev_static_mem_mb: float = 0.0

# Live aggregated stats
var current_ms: float = 16.67
var current_fps: float = 60.0
var avg_ms: float = 16.67
var avg_fps: float = 60.0
var low1_fps: float = 60.0
var p95_ms: float = 16.67
var p99_ms: float = 16.67
var peak_5s_ms: float = 16.67
var session_peak_ms: float = 0.0
var last_process_ms: float = 0.0
var last_physics_ms: float = 0.0
var last_nav_ms: float = 0.0
var last_gpu_wait_ms: float = 0.0
var last_draw_calls: int = 0
var last_primitives: int = 0
var last_vram_mb: float = 0.0
var last_static_mem_mb: float = 0.0
var last_nodes: int = 0
var last_orphans: int = 0

var spike_count: int = 0
var severe_spike_count: int = 0
var freeze_count: int = 0
var cause_counts: Dictionary = {}
var region_spike_counts: Dictionary = {}
var recent_spikes: Array[Dictionary] = []
var worst_spikes: Array[Dictionary] = []
var last_spike: Dictionary = {}

var _peak_5s_timer: float = 0.0
var _peak_5s_running: float = 0.0


func init_session(p_session_dir: String) -> void:
	session_dir = p_session_dir
	spikes_log_path = session_dir.path_join("frametime_spikes.jsonl")
	summary_md_path = session_dir.path_join("session_summary.md")
	ring_frame_ms.resize(RING_CAPACITY)
	ring_process_ms.resize(RING_CAPACITY)
	ring_physics_ms.resize(RING_CAPACITY)
	ring_frame_ms.fill(16.67)
	ring_process_ms.fill(0.0)
	ring_physics_ms.fill(0.0)
	ring_head = 0
	ring_filled = 0
	_last_tick_usec = Time.get_ticks_usec()
	_frame_count = 0
	_session_elapsed = 0.0
	_region_grace_timer = 2.0
	_last_jsonl_flush_t = 0.0
	_last_spike_log_t = -10.0
	_pending_jsonl_lines = PackedStringArray()
	suppressed_spikes = 0
	spike_count = 0
	severe_spike_count = 0
	freeze_count = 0
	cause_counts.clear()
	region_spike_counts.clear()
	recent_spikes.clear()
	worst_spikes.clear()
	last_spike.clear()
	_snapshot_prev_counters()


func notify_region_transition(grace_sec: float = 2.0) -> void:
	_region_grace_timer = maxf(_region_grace_timer, grace_sec)
	_last_tick_usec = Time.get_ticks_usec()


func reset_tick_clock() -> void:
	_last_tick_usec = Time.get_ticks_usec()


func _snapshot_prev_counters() -> void:
	_prev_nodes = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	_prev_orphans = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_prev_draw_calls = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_prev_primitives = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	_prev_vram_mb = float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1048576.0
	_prev_static_mem_mb = float(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1048576.0


func sample_frame(delta: float, context_cb: Callable = Callable(), forced_frame_ms: float = -1.0) -> Dictionary:
	var now_usec := Time.get_ticks_usec()
	var raw_ms := forced_frame_ms
	if raw_ms < 0.0:
		if _last_tick_usec <= 0:
			raw_ms = maxf(0.1, delta * 1000.0)
		else:
			raw_ms = maxf(0.05, float(now_usec - _last_tick_usec) / 1000.0)
	_last_tick_usec = now_usec
	_frame_count += 1
	_session_elapsed += maxf(0.0, delta)
	if _region_grace_timer > 0.0:
		_region_grace_timer = maxf(0.0, _region_grace_timer - maxf(0.0, delta))

	var proc_ms := float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0
	var phys_ms := float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0
	var nav_ms := float(Performance.get_monitor(Performance.TIME_NAVIGATION_PROCESS)) * 1000.0
	var gpu_wait_ms := maxf(0.0, raw_ms - proc_ms - phys_ms - nav_ms)

	var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var draw_calls := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var primitives := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var vram_mb := float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1048576.0
	var static_mem_mb := float(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1048576.0

	var d_nodes := nodes - _prev_nodes
	var d_orphans := orphans - _prev_orphans
	var d_draw_calls := draw_calls - _prev_draw_calls
	var d_primitives := primitives - _prev_primitives
	var d_vram_mb := vram_mb - _prev_vram_mb
	var d_static_mb := static_mem_mb - _prev_static_mem_mb

	_prev_nodes = nodes
	_prev_orphans = orphans
	_prev_draw_calls = draw_calls
	_prev_primitives = primitives
	_prev_vram_mb = vram_mb
	_prev_static_mem_mb = static_mem_mb

	# Store into ring buffer
	ring_frame_ms[ring_head] = raw_ms
	ring_process_ms[ring_head] = proc_ms
	ring_physics_ms[ring_head] = phys_ms
	ring_head = (ring_head + 1) % RING_CAPACITY
	ring_filled = mini(RING_CAPACITY, ring_filled + 1)

	current_ms = raw_ms
	current_fps = 1000.0 / maxf(0.1, raw_ms)
	last_process_ms = proc_ms
	last_physics_ms = phys_ms
	last_nav_ms = nav_ms
	last_gpu_wait_ms = gpu_wait_ms
	last_draw_calls = draw_calls
	last_primitives = primitives
	last_vram_mb = vram_mb
	last_static_mem_mb = static_mem_mb
	last_nodes = nodes
	last_orphans = orphans

	if raw_ms > session_peak_ms and _frame_count > 3:
		session_peak_ms = raw_ms

	_peak_5s_running = maxf(_peak_5s_running, raw_ms)
	_peak_5s_timer += maxf(0.0, delta)
	if _peak_5s_timer >= 5.0:
		peak_5s_ms = _peak_5s_running
		_peak_5s_running = raw_ms
		_peak_5s_timer = 0.0
	else:
		peak_5s_ms = maxf(peak_5s_ms, raw_ms)

	# Recompute percentiles every 10 frames (cheap & accurate)
	if _frame_count % 10 == 0 or ring_filled < 10:
		_recompute_percentiles()

	var spike_rec: Dictionary = {}
	if _frame_count > 2 and raw_ms >= spike_warn_ms:
		# Rate-limit disk spike records to avoid flooding when running steadily at 20-30 FPS,
		# while always recording severe/freeze spikes immediately.
		var is_major := raw_ms >= spike_severe_ms
		if is_major or (_session_elapsed - _last_spike_log_t) >= 0.45:
			_last_spike_log_t = _session_elapsed
			var ctx: Dictionary = context_cb.call() if context_cb.is_valid() else {}
			spike_rec = _record_spike(
				raw_ms, delta * 1000.0, proc_ms, phys_ms, nav_ms, gpu_wait_ms,
				nodes, orphans, draw_calls, primitives, vram_mb, static_mem_mb,
				d_nodes, d_orphans, d_draw_calls, d_primitives, d_vram_mb, d_static_mb,
				ctx
			)
		else:
			suppressed_spikes += 1

	# Flush buffered spike JSONL lines every 2.0s instead of opening/flushing disk every frame
	if not _pending_jsonl_lines.is_empty() and (_session_elapsed - _last_jsonl_flush_t) >= 2.0:
		_last_jsonl_flush_t = _session_elapsed
		flush_pending_spikes()
		_last_tick_usec = Time.get_ticks_usec()

	# Periodic summary flush every 20s if spikes occurred
	if spike_count > 0 and (_session_elapsed - _last_summary_flush_t) >= 20.0:
		_last_summary_flush_t = _session_elapsed
		write_summary_markdown()
		_last_tick_usec = Time.get_ticks_usec()

	return spike_rec


func _recompute_percentiles() -> void:
	if ring_filled <= 0:
		return
	var vals: Array[float] = []
	vals.resize(ring_filled)
	var sum_ms := 0.0
	for i in range(ring_filled):
		var v := ring_frame_ms[i]
		vals[i] = v
		sum_ms += v
	vals.sort()
	avg_ms = sum_ms / float(ring_filled)
	avg_fps = 1000.0 / maxf(0.1, avg_ms)
	var idx95 := clampi(int(floor(float(ring_filled - 1) * 0.95)), 0, ring_filled - 1)
	var idx99 := clampi(int(floor(float(ring_filled - 1) * 0.99)), 0, ring_filled - 1)
	p95_ms = vals[idx95]
	p99_ms = vals[idx99]
	low1_fps = 1000.0 / maxf(0.1, p99_ms)


func _record_spike(
	raw_ms: float, engine_delta_ms: float, proc_ms: float, phys_ms: float, nav_ms: float, gpu_wait_ms: float,
	nodes: int, orphans: int, draw_calls: int, primitives: int, vram_mb: float, static_mem_mb: float,
	d_nodes: int, d_orphans: int, d_draw_calls: int, d_primitives: int, d_vram_mb: float, d_static_mb: float,
	ctx: Dictionary
) -> Dictionary:
	spike_count += 1
	var severity := "WARN"
	if raw_ms >= spike_freeze_ms:
		severity = "FREEZE"
		freeze_count += 1
		severe_spike_count += 1
	elif raw_ms >= spike_severe_ms:
		severity = "SEVERE"
		severe_spike_count += 1

	var causes := _infer_causes(
		raw_ms, proc_ms, phys_ms, nav_ms, gpu_wait_ms,
		draw_calls, primitives, d_nodes, d_orphans, d_vram_mb, d_static_mb
	)
	for c in causes:
		cause_counts[c] = int(cause_counts.get(c, 0)) + 1

	var reg_key := str(ctx.get("region_id", "unknown"))
	region_spike_counts[reg_key] = int(region_spike_counts.get(reg_key, 0)) + 1

	var rec := {
		"spike_id": spike_count,
		"utc_time": Time.get_datetime_string_from_system(false, true),
		"session_sec": snappedf(_session_elapsed, 0.01),
		"frame": _frame_count,
		"severity": severity,
		"frame_ms": snappedf(raw_ms, 0.01),
		"engine_delta_ms": snappedf(engine_delta_ms, 0.01),
		"fps_equiv": snappedf(1000.0 / maxf(0.1, raw_ms), 0.1),
		"breakdown_ms": {
			"process": snappedf(proc_ms, 0.02),
			"physics": snappedf(phys_ms, 0.02),
			"navigation": snappedf(nav_ms, 0.02),
			"gpu_or_wait": snappedf(gpu_wait_ms, 0.02),
		},
		"counters": {
			"nodes": nodes,
			"orphans": orphans,
			"draw_calls": draw_calls,
			"primitives": primitives,
			"vram_mb": snappedf(vram_mb, 0.1),
			"static_mem_mb": snappedf(static_mem_mb, 0.1),
		},
		"deltas": {
			"d_nodes": d_nodes,
			"d_orphans": d_orphans,
			"d_draw_calls": d_draw_calls,
			"d_primitives": d_primitives,
			"d_vram_mb": snappedf(d_vram_mb, 0.2),
			"d_static_mb": snappedf(d_static_mb, 0.2),
		},
		"likely_causes": causes,
		"during_region_load_grace": _region_grace_timer > 0.0,
		"context": ctx,
	}

	last_spike = rec
	recent_spikes.append(rec)
	if recent_spikes.size() > MAX_RECENT_SPIKES:
		recent_spikes.pop_front()

	worst_spikes.append(rec)
	worst_spikes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("frame_ms", 0.0)) > float(b.get("frame_ms", 0.0))
	)
	if worst_spikes.size() > 15:
		worst_spikes.resize(15)

	_pending_jsonl_lines.append(JSON.stringify(rec))
	if _pending_jsonl_lines.size() >= 12:
		flush_pending_spikes()
	return rec


func _infer_causes(
	raw_ms: float, proc_ms: float, phys_ms: float, nav_ms: float, gpu_wait_ms: float,
	draw_calls: int, primitives: int, d_nodes: int, d_orphans: int, d_vram_mb: float, d_static_mb: float
) -> Array[String]:
	var causes: Array[String] = []
	if _region_grace_timer > 0.0:
		causes.append("REGION_STREAM_OR_LOAD")
	if proc_ms >= maxf(10.0, raw_ms * 0.40):
		causes.append("GDSCRIPT_PROCESS_SPIKE")
	if phys_ms >= maxf(8.0, raw_ms * 0.30):
		causes.append("PHYSICS_SOLVER_SPIKE")
	if nav_ms >= 4.0:
		causes.append("NAVIGATION_SPIKE")
	if abs(d_nodes) >= 20:
		causes.append("NODE_SPAWN_BURST")
	if d_orphans >= 10:
		causes.append("ORPHAN_NODE_LEAK")
	if d_vram_mb >= 4.0 or d_static_mb >= 8.0:
		causes.append("ASSET_OR_SHADER_UPLOAD")
	if draw_calls >= 1200 or primitives >= 1200000:
		causes.append("HIGH_DRAW_CALLS_OR_TRIS")
	if gpu_wait_ms >= maxf(18.0, raw_ms * 0.55):
		causes.append("GPU_SHADER_OR_VSYNC_STALL")
	if causes.is_empty():
		causes.append("UNCLASSIFIED_STALL")
	return causes


func flush_pending_spikes() -> void:
	if spikes_log_path.is_empty() or _pending_jsonl_lines.is_empty():
		return
	var fa: FileAccess = null
	if FileAccess.file_exists(spikes_log_path):
		fa = FileAccess.open(spikes_log_path, FileAccess.READ_WRITE)
		if fa != null:
			fa.seek_end()
	else:
		fa = FileAccess.open(spikes_log_path, FileAccess.WRITE)
	if fa != null:
		for line in _pending_jsonl_lines:
			fa.store_line(line)
		fa.flush()
		fa.close()
	_pending_jsonl_lines = PackedStringArray()


func write_summary_markdown() -> String:
	flush_pending_spikes()
	if summary_md_path.is_empty():
		return ""
	var lines: PackedStringArray = PackedStringArray()
	lines.append("# Debug Playthrough Frametime & Spike Summary")
	lines.append("")
	lines.append("- **Generated:** %s" % Time.get_datetime_string_from_system(false, true))
	lines.append("- **Session Duration:** %.1fs (%d frames)" % [_session_elapsed, _frame_count])
	lines.append("- **Thresholds:** Warn >= %.0fms | Severe >= %.0fms | Freeze >= %.0fms" % [spike_warn_ms, spike_severe_ms, spike_freeze_ms])
	lines.append("- **Rolling FPS:** Avg `%.1f` (%.1fms) | 1%% Low `%.1f` (P99 %.1fms) | P95 `%.1fms` | Session Peak `%.1fms`" % [
		avg_fps, avg_ms, low1_fps, p99_ms, p95_ms, session_peak_ms
	])
	lines.append("- **Total Spikes:** `%d` (`%d` severe, `%d` freezes)" % [spike_count, severe_spike_count, freeze_count])
	lines.append("- **Raw Spike Log:** `%s`" % spikes_log_path)
	lines.append("")

	if not cause_counts.is_empty():
		lines.append("## Spike Cause Breakdown")
		lines.append("| Likely Cause | Hits |")
		lines.append("| :--- | ---: |")
		var ckeys := cause_counts.keys()
		ckeys.sort_custom(func(a, b): return int(cause_counts[a]) > int(cause_counts[b]))
		for k in ckeys:
			lines.append("| `%s` | %d |" % [str(k), int(cause_counts[k])])
		lines.append("")

	if not region_spike_counts.is_empty():
		lines.append("## Spikes by Region")
		lines.append("| Region | Spikes |")
		lines.append("| :--- | ---: |")
		for rk in region_spike_counts.keys():
			lines.append("| `%s` | %d |" % [str(rk), int(region_spike_counts[rk])])
		lines.append("")

	if not worst_spikes.is_empty():
		lines.append("## Top Worst Frametime Spikes")
		lines.append("| # | Time | Frame ms | Proc / Phys / GPU ms | Region | Pos | Draw / Nodes (dNodes) | Likely Causes |")
		lines.append("| ---: | ---: | ---: | :--- | :--- | :--- | :--- | :--- |")
		for s in worst_spikes:
			var bd: Dictionary = s.get("breakdown_ms", {})
			var ct: Dictionary = s.get("counters", {})
			var dt: Dictionary = s.get("deltas", {})
			var ctx: Dictionary = s.get("context", {})
			var pos_arr: Array = ctx.get("player_pos", [0.0, 0.0, 0.0])
			var pos_s := "(%.1f, %.1f, %.1f)" % [
				float(pos_arr[0]) if pos_arr.size() > 0 else 0.0,
				float(pos_arr[1]) if pos_arr.size() > 1 else 0.0,
				float(pos_arr[2]) if pos_arr.size() > 2 else 0.0,
			]
			var causes_s := ", ".join(s.get("likely_causes", []))
			lines.append("| %d | %.1fs | **%.1fms** (%s) | %.1f / %.1f / %.1f | `%s` | `%s` | %d / %d (%+d) | `%s` |" % [
				int(s.get("spike_id", 0)),
				float(s.get("session_sec", 0.0)),
				float(s.get("frame_ms", 0.0)),
				str(s.get("severity", "WARN")),
				float(bd.get("process", 0.0)),
				float(bd.get("physics", 0.0)),
				float(bd.get("gpu_or_wait", 0.0)),
				str(ctx.get("region_id", "?")),
				pos_s,
				int(ct.get("draw_calls", 0)),
				int(ct.get("nodes", 0)),
				int(dt.get("d_nodes", 0)),
				causes_s,
			])
		lines.append("")

	var fa := FileAccess.open(summary_md_path, FileAccess.WRITE)
	if fa != null:
		fa.store_string("\n".join(lines))
		fa.flush()
		fa.close()
	return summary_md_path


func get_compact_summary() -> Dictionary:
	# Flat primitives only — NEVER embed `last_spike` (which holds `context`) to prevent recursive JSON explosion!
	var ls_ms := float(last_spike.get("frame_ms", 0.0)) if not last_spike.is_empty() else 0.0
	var ls_sev := str(last_spike.get("severity", "")) if not last_spike.is_empty() else ""
	var ls_causes: Array = last_spike.get("likely_causes", []).duplicate() if not last_spike.is_empty() else []
	return {
		"current_ms": snappedf(current_ms, 0.1),
		"current_fps": snappedf(current_fps, 0.1),
		"avg_fps": snappedf(avg_fps, 0.1),
		"avg_ms": snappedf(avg_ms, 0.1),
		"low1_fps": snappedf(low1_fps, 0.1),
		"p95_ms": snappedf(p95_ms, 0.1),
		"p99_ms": snappedf(p99_ms, 0.1),
		"peak_5s_ms": snappedf(peak_5s_ms, 0.1),
		"session_peak_ms": snappedf(session_peak_ms, 0.1),
		"process_ms": snappedf(last_process_ms, 0.1),
		"physics_ms": snappedf(last_physics_ms, 0.1),
		"gpu_wait_ms": snappedf(last_gpu_wait_ms, 0.1),
		"draw_calls": last_draw_calls,
		"primitives": last_primitives,
		"vram_mb": snappedf(last_vram_mb, 0.1),
		"nodes": last_nodes,
		"orphans": last_orphans,
		"spike_count": spike_count,
		"severe_spike_count": severe_spike_count,
		"freeze_count": freeze_count,
		"suppressed_spikes": suppressed_spikes,
		"last_spike_ms": ls_ms,
		"last_spike_sev": ls_sev,
		"last_spike_causes": ls_causes,
	}
