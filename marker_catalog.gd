extends RefCounted

enum { RIFLE, SNIPER, LAUNCHER, COMPACT, CARBINE, PUMP, SCOUT, PISTOL }
enum { SINGLE, SEMI, BURST, AUTO }

const NAMES := ["Semi-auto rifle", "Sniper-style marker", "Paint grenade launcher", "Compact auto",
	"Burst carbine", "Pump scatter marker", "Quiet scout marker", "Service pistol"]
const MODES := [SEMI, SINGLE, SINGLE, AUTO, BURST, SINGLE, SEMI, SINGLE]
const MAGAZINES := [16, 5, 3, 22, 18, 5, 8, 12]
const RELOADS := [1.8, 1.2, 2.0, 2.2, 1.9, 2.4, 1.1, 1.0]
const INTERVALS := [1.0 / 6.0, 0.57, 0.77, 0.1, 0.12, 0.83, 0.24, 0.25]
const SPEEDS := [48.0, 66.0, 29.0, 40.0, 51.0, 39.0, 35.0, 42.0]
const HEARING := [15.0, 17.0, 20.0, 15.0, 15.0, 17.0, 7.0, 13.0]
const SPREAD := [0.022, 0.065, 0.027, 0.032, 0.019, 0.018, 0.020, 0.030]
const AIM_SPREAD := [0.008, 0.002, 0.016, 0.022, 0.007, 0.009, 0.011, 0.012]
const ZOOM := [12.0, 52.0, 5.0, 6.0, 14.0, 5.0, 40.0, 4.0]
# Shots drift past this distance (meters); zero means the weapon has no extra falloff.
const ACCURATE_RANGE := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 18.0]
const TRADEOFFS := [
	"Reliable at midrange · slower than full auto",
	"Best zoom and aimed precision · poor hip-fire accuracy",
	"Splashes around cover · loud with a small magazine",
	"Fastest fire rate · spread grows through the magazine",
	"Predictable 3-shot burst · pause between bursts",
	"Wide pattern up close · slow follow-up shots",
	"Quietest and quick to reload · slower paintballs",
	"Decent fire rate and range · drifts off target at distance",
]
const TRIGGERS := ["Tap once", "Tap once / hold for 3 shots", "3 shots per press", "One press empties the magazine"]

static func has_scope(id: int) -> bool:
	return id == SNIPER or id == SCOUT

static func description(id: int) -> String:
	return "%s\n%d rounds  ·  %.1f s reload\n%s" % [TRADEOFFS[id], MAGAZINES[id], RELOADS[id], TRIGGERS[MODES[id]]]
