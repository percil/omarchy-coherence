.pragma library

// Pure logic for the coherence plugin: settings, reminder scheduling and the
// breathing wave. No QML here, so node can test it (tests/Model.test.js).

var DEFAULTS = {
  enabled: true,        // periodic reminders on/off
  intervalMin: 120,     // minutes between reminders
  durationMin: 5,       // default session length
  bpm: 6,               // breaths per minute (0.1 Hz = 5 s in / 5 s out)
  startHour: 0,         // optional quiet hours: reminders only between
  endHour: 24           // startHour and endHour (0-24 = all day)
}

var LIMITS = {
  intervalMin: [15, 480],
  durationMin: [1, 30],
  bpm: [4.5, 7],
  startHour: [0, 23],
  endHour: [1, 24]
}

// One press of Left/Right (or one click on a field arrow) moves a setting by
// this much. The panel's keyboard cursor and its mouse controls share it.
var STEPS = {
  durationMin: 1,
  bpm: 0.5,
  intervalMin: 15,
  startHour: 1,
  endHour: 1
}

// A reminder that was due more than this long ago (machine asleep, shell
// down) is not sent late: the schedule restarts from now instead.
var STALE_MS = 15 * 60 * 1000

function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)) }

function num(v, fallback) {
  var n = Number(v)
  return isFinite(n) ? n : fallback
}

function sanitizeConfig(raw) {
  var src = (raw && typeof raw === "object") ? raw : {}
  var out = {}
  out.enabled = src.enabled === undefined ? DEFAULTS.enabled : src.enabled === true
  for (var key in LIMITS) {
    var lim = LIMITS[key]
    out[key] = clamp(num(src[key], DEFAULTS[key]), lim[0], lim[1])
  }
  out.intervalMin = Math.round(out.intervalMin)
  out.durationMin = Math.round(out.durationMin)
  out.startHour = Math.round(out.startHour)
  out.endHour = Math.round(out.endHour)
  out.bpm = Math.round(out.bpm * 2) / 2   // half-breath steps: 4.5, 5, 5.5 ...
  return out
}

// The config patch one keyboard step makes on `key` (dir > 0 up, < 0 down),
// or null when the key has no step or the value already sits at its limit.
function stepConfig(config, key, dir) {
  if (!dir || !Object.prototype.hasOwnProperty.call(STEPS, key)) return null
  var cfg = sanitizeConfig(config)
  var lim = LIMITS[key]
  var next = clamp(cfg[key] + (dir > 0 ? 1 : -1) * STEPS[key], lim[0], lim[1])
  if (next === cfg[key]) return null
  var patch = {}
  patch[key] = next
  return patch
}

function sanitizeState(raw) {
  var src = (raw && typeof raw === "object") ? raw : {}
  return {
    config: sanitizeConfig(src.config),
    nextDue: num(src.nextDue, 0),
    snoozed: src.snoozed === true,
    // True while we, not the user, turned "stay awake" on for a session.
    stayAwakeOwned: src.stayAwakeOwned === true,
    lastSession: num(src.lastSession, 0),
    dayKey: typeof src.dayKey === "string" ? src.dayKey.slice(0, 10) : "",
    dayCount: Math.max(0, Math.round(num(src.dayCount, 0)))
  }
}

function dayKey(ms) {
  var d = new Date(ms)
  function two(n) { return (n < 10 ? "0" : "") + n }
  return d.getFullYear() + "-" + two(d.getMonth() + 1) + "-" + two(d.getDate())
}

// Sessions done today (the counter resets at local midnight).
function todayCount(state, nowMs) {
  return state.dayKey === dayKey(nowMs) ? state.dayCount : 0
}

function withSessionDone(state, nowMs, cfg) {
  var next = Object.assign({}, state)
  next.dayCount = todayCount(state, nowMs) + 1
  next.dayKey = dayKey(nowMs)
  next.lastSession = nowMs
  next.snoozed = false
  next.nextDue = nowMs + cfg.intervalMin * 60000
  return next
}

// Local hours [startHour, endHour). startHour > endHour wraps past midnight.
function inActiveHours(ms, cfg) {
  var h = new Date(ms).getHours()
  if (cfg.startHour === cfg.endHour) return true
  if (cfg.startHour < cfg.endHour) return h >= cfg.startHour && h < cfg.endHour
  return h >= cfg.startHour || h < cfg.endHour
}

// What the scheduler should do at `nowMs`. Returns
//   { action: "wait" }                       nothing due yet
//   { action: "notify", nextDue }            send a reminder
//   { action: "skip", reason, nextDue }      due, but silently skipped
// `dnd` is the notification do-not-disturb state, `busy` true while a
// session is running.
function decide(nowMs, state, dnd, busy) {
  var cfg = state.config
  var interval = cfg.intervalMin * 60000
  if (!cfg.enabled) return { action: "wait" }
  if (!state.nextDue) return { action: "skip", reason: "unscheduled", nextDue: nowMs + interval }
  if (nowMs < state.nextDue) return { action: "wait" }
  var next = nowMs + interval
  if (nowMs - state.nextDue > STALE_MS) return { action: "skip", reason: "stale", nextDue: next }
  if (busy) return { action: "skip", reason: "busy", nextDue: next }
  if (dnd) return { action: "skip", reason: "dnd", nextDue: next }
  if (!inActiveHours(nowMs, cfg)) return { action: "skip", reason: "hours", nextDue: next }
  return { action: "notify", nextDue: next }
}

// ---- Breathing ------------------------------------------------------------

function periodSec(bpm) { return 60 / bpm }

// A session always ends on a whole breath, closest to the asked duration.
function sessionCycles(durationMin, bpm) {
  return Math.max(1, Math.round(durationMin * bpm))
}

function sessionSec(durationMin, bpm) {
  return sessionCycles(durationMin, bpm) * periodSec(bpm)
}

// Height of the guide at time t (seconds), in [-1, 1]. Starts at the trough,
// so the first movement is an inhale: rising half = inhale, falling = exhale.
function wave(t, bpm) {
  return -Math.cos(2 * Math.PI * t / periodSec(bpm))
}

// "in" while the curve rises, "out" while it falls.
function phase(t, bpm) {
  var T = periodSec(bpm)
  var s = ((t % T) + T) % T
  return s < T / 2 ? "in" : "out"
}

// Seconds left in the current half-breath, rounded up for display.
function phaseRemaining(t, bpm) {
  var half = periodSec(bpm) / 2
  var s = ((t % half) + half) % half
  return Math.max(1, Math.ceil(half - s - 1e-6))
}

if (typeof module !== "undefined") {
  module.exports = {
    DEFAULTS: DEFAULTS, LIMITS: LIMITS, STEPS: STEPS, STALE_MS: STALE_MS,
    sanitizeConfig: sanitizeConfig, stepConfig: stepConfig, sanitizeState: sanitizeState,
    dayKey: dayKey, todayCount: todayCount, withSessionDone: withSessionDone,
    inActiveHours: inActiveHours, decide: decide,
    periodSec: periodSec, sessionCycles: sessionCycles, sessionSec: sessionSec,
    wave: wave, phase: phase, phaseRemaining: phaseRemaining
  }
}
