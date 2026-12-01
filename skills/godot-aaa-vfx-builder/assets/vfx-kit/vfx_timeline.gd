class_name VfxTimeline
extends RefCounted
## Analytical 5-beat timing for signature VFX. Everything is a pure function of
## effect age `t` (seconds), so pause, hitstop, slow-mo, scrubbing, and
## screenshot baselines are deterministic. See references/vfx-architecture.md.
##
##   Anticipation -> Telegraph -> Hold (implosion dip) -> Payload (climax spike,
##   sustain) -> Aftermath (cooling).

enum Phase { ANTICIPATION, TELEGRAPH, HOLD, PAYLOAD, AFTERMATH, DONE }

## Phase end times as fractions of `duration`.
var duration := 1.6
var anticipation_end := 0.20
var telegraph_end := 0.35
var hold_end := 0.45
var payload_end := 0.80

var peak_intensity := 3.0       # HDR gain at the climax frame
var sustain_intensity := 0.9    # payload plateau
var decay_rate := 6.0           # climax decay speed (higher = snappier)


func _init(total_duration: float = 1.6) -> void:
	duration = total_duration


# --- easing ---------------------------------------------------------------

static func ease_in_cubic(x: float) -> float:
	var c := clampf(x, 0.0, 1.0)
	return c * c * c


static func ease_out_cubic(x: float) -> float:
	return 1.0 - pow(1.0 - clampf(x, 0.0, 1.0), 3.0)


static func ease_out_expo(x: float) -> float:
	var c := clampf(x, 0.0, 1.0)
	return 1.0 if c >= 1.0 else 1.0 - pow(2.0, -10.0 * c)


static func ease_out_back(x: float) -> float:
	var c := clampf(x, 0.0, 1.0)
	var c1 := 1.70158
	var c3 := c1 + 1.0
	return 1.0 + c3 * pow(c - 1.0, 3.0) + c1 * pow(c - 1.0, 2.0)


# --- evaluation -------------------------------------------------------------

func phase_at(t: float) -> Phase:
	var u := t / maxf(duration, 0.0001)
	if u < 0.0 or u >= 1.0:
		return Phase.DONE
	if u < anticipation_end:
		return Phase.ANTICIPATION
	if u < telegraph_end:
		return Phase.TELEGRAPH
	if u < hold_end:
		return Phase.HOLD
	if u < payload_end:
		return Phase.PAYLOAD
	return Phase.AFTERMATH


## Intensity (HDR gain driver) at effect age `t`.
func intensity_at(t: float) -> float:
	var u := t / maxf(duration, 0.0001)
	if u <= 0.0 or u >= 1.0:
		return 0.0
	if u < anticipation_end:
		return ease_in_cubic(u / anticipation_end) * 0.35
	if u < telegraph_end:
		return 0.35 + 0.15 * (u - anticipation_end) / (telegraph_end - anticipation_end)
	if u < hold_end:
		# Implosion dip: energy collapses just before the climax.
		var k := (u - telegraph_end) / (hold_end - telegraph_end)
		return lerpf(0.5, 0.05, ease_in_cubic(k))
	if u < payload_end:
		var p := (u - hold_end) / (payload_end - hold_end)
		return sustain_intensity + (peak_intensity - sustain_intensity) * exp(-decay_rate * p)
	var end_value := sustain_intensity + (peak_intensity - sustain_intensity) * exp(-decay_rate)
	var a := (u - payload_end) / (1.0 - payload_end)
	return end_value * (1.0 - ease_out_cubic(a))


## Progress 0..1 inside the current phase.
func phase_progress_at(t: float) -> float:
	var u := t / maxf(duration, 0.0001)
	var bounds := [0.0, anticipation_end, telegraph_end, hold_end, payload_end, 1.0]
	for i in 5:
		if u < bounds[i + 1]:
			return clampf((u - bounds[i]) / (bounds[i + 1] - bounds[i]), 0.0, 1.0)
	return 1.0


## Time of the climax frame (end of the hold).
func climax_time() -> float:
	return hold_end * duration


## 0 -> 1 across the payload+aftermath, for erosion/dissolve uniforms.
func erosion_at(t: float) -> float:
	var u := t / maxf(duration, 0.0001)
	return clampf((u - hold_end) / (1.0 - hold_end), 0.0, 1.0)


# --- cue sheets (audio sync) ---------------------------------------------------

## cues: Array of {"id": String, "at": float (seconds)}. Returns the ids whose
## time was crossed between prev_t (exclusive) and curr_t (inclusive).
## If time went backwards (scrub, restart) returns [] — the caller must stop
## active ability sounds and reset its cursor to curr_t.
static func collect_crossed_cues(cues: Array, prev_t: float, curr_t: float) -> Array[String]:
	var crossed: Array[String] = []
	if curr_t < prev_t:
		return crossed
	for cue in cues:
		var at: float = cue["at"]
		if prev_t < at and at <= curr_t:
			crossed.append(String(cue["id"]))
	return crossed


# --- clock -----------------------------------------------------------------------

## `_process(delta)` is scaled by Engine.time_scale. Effects that must keep
## playing at real speed through hitstop use this.
static func real_delta(delta: float) -> float:
	return delta / maxf(Engine.time_scale, 0.0001)
