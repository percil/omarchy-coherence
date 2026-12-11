// Run: node tests/Model.test.js
const assert = require("assert")
const fs = require("fs")
const path = require("path")
const vm = require("vm")

// Model.js starts with a QML-only `.pragma library` line; strip it for node.
const src = fs.readFileSync(path.join(__dirname, "..", "Model.js"), "utf8").replace(/^\.pragma library\s*/, "")
const sandbox = { module: { exports: {} } }
vm.runInNewContext(src, sandbox)
const M = sandbox.module.exports

const at = (h, m = 0) => new Date(2026, 10, 30, h, m, 0).getTime()
const state = (over = {}) => M.sanitizeState(Object.assign({ config: {} }, over))

// --- config sanitizing
const c = M.sanitizeConfig({ intervalMin: "5", bpm: 9, durationMin: 2.6, enabled: "yes" })
assert.strictEqual(c.intervalMin, 15)      // clamped up
assert.strictEqual(c.bpm, 7)               // clamped down
assert.strictEqual(c.durationMin, 3)       // rounded
assert.strictEqual(c.enabled, false)       // only literal true enables
assert.strictEqual(M.sanitizeConfig(null).intervalMin, 120)
assert.strictEqual(M.sanitizeConfig({ bpm: 5.3 }).bpm, 5.5)
assert.strictEqual(M.sanitizeState("garbage").config.durationMin, 5)
assert.strictEqual(M.sanitizeState({ stayAwakeOwned: "yes" }).stayAwakeOwned, false)
assert.strictEqual(M.sanitizeState({ stayAwakeOwned: true }).stayAwakeOwned, true)

// --- scheduling
const s = state({ nextDue: at(10) })
assert.strictEqual(M.decide(at(9, 59), s, false, false).action, "wait")
let d = M.decide(at(10, 1), s, false, false)
assert.strictEqual(d.action, "notify")
assert.strictEqual(d.nextDue, at(12, 1))
d = M.decide(at(10, 1), s, true, false)                 // DND on: nothing sent
assert.deepStrictEqual([d.action, d.reason], ["skip", "dnd"])
assert.strictEqual(d.nextDue, at(12, 1))                // next try one interval later
assert.strictEqual(M.decide(at(10, 1), s, false, true).reason, "busy")
assert.strictEqual(M.decide(at(11), s, false, false).reason, "stale")   // woke from suspend
assert.strictEqual(M.decide(at(22, 5), state({ nextDue: at(22) }), false, false).action, "notify")   // all day by default
assert.strictEqual(M.decide(at(22, 5), state({ nextDue: at(22), config: { startHour: 8, endHour: 21 } }), false, false).reason, "hours")
assert.strictEqual(M.decide(at(10), state({ nextDue: 0 }), false, false).reason, "unscheduled")
assert.strictEqual(M.decide(at(10, 1), state({ nextDue: at(10), config: { enabled: false } }), false, false).action, "wait")

// --- active hours, including a window that wraps past midnight
const cfg = M.sanitizeConfig({ startHour: 8, endHour: 21 })
assert.strictEqual(M.inActiveHours(at(8), cfg), true)
assert.strictEqual(M.inActiveHours(at(21), cfg), false)
const night = M.sanitizeConfig({ startHour: 22, endHour: 6 })
assert.strictEqual(M.inActiveHours(at(23), night), true)
assert.strictEqual(M.inActiveHours(at(12), night), false)

// --- session bookkeeping
let done = M.withSessionDone(state({ dayKey: "2026-11-29", dayCount: 3 }), at(9), cfg)
assert.strictEqual(done.dayCount, 1)                    // new day resets
done = M.withSessionDone(done, at(13), cfg)
assert.strictEqual(done.dayCount, 2)
assert.strictEqual(done.nextDue, at(15))
assert.strictEqual(M.todayCount(done, at(23)), 2)

// --- breathing wave
assert.strictEqual(M.periodSec(6), 10)
assert.strictEqual(M.sessionCycles(5, 6), 30)           // 30 whole breaths
assert.strictEqual(M.sessionSec(5, 6), 300)
assert.strictEqual(M.sessionCycles(5, 5.5), 28)         // 27.5 rounds to a whole breath
assert.ok(Math.abs(M.wave(0, 6) + 1) < 1e-9)            // starts at the trough
assert.ok(Math.abs(M.wave(5, 6) - 1) < 1e-9)            // top after the inhale
assert.strictEqual(M.phase(0.1, 6), "in")
assert.strictEqual(M.phase(4.9, 6), "in")
assert.strictEqual(M.phase(5.1, 6), "out")
assert.strictEqual(M.phase(10.1, 6), "in")
assert.strictEqual(M.phaseRemaining(0.2, 6), 5)
assert.strictEqual(M.phaseRemaining(4.5, 6), 1)
assert.strictEqual(M.phaseRemaining(7.2, 6), 3)

// --- keyboard steps (objects come from another vm realm: compare as JSON)
const step = (...a) => JSON.parse(JSON.stringify(M.stepConfig(...a)))
const base = M.sanitizeConfig({})
assert.deepStrictEqual(step(base, "durationMin", 1), { durationMin: 6 })
assert.deepStrictEqual(step(base, "bpm", -1), { bpm: 5.5 })
assert.deepStrictEqual(step(base, "intervalMin", 1), { intervalMin: 135 })
assert.deepStrictEqual(step(base, "endHour", -1), { endHour: 23 })
assert.strictEqual(M.stepConfig(base, "endHour", 1), null)          // already at 24
assert.strictEqual(M.stepConfig(base, "startHour", -1), null)       // already at 0
assert.strictEqual(M.stepConfig({ bpm: 7 }, "bpm", 1), null)
assert.deepStrictEqual(step({ intervalMin: 20 }, "intervalMin", -1), { intervalMin: 15 })  // clamps
assert.strictEqual(M.stepConfig(base, "enabled", 1), null)          // not a stepped setting
assert.strictEqual(M.stepConfig(base, "toString", 1), null)
assert.strictEqual(M.stepConfig(base, "durationMin", 0), null)

console.log("coherence Model: all tests passed")
