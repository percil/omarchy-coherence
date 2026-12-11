import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Cardiac coherence: one instance per shell. Owns the settings, the reminder
// schedule and the fullscreen breathing guide, so the bar widget (one per
// monitor) never sends duplicate reminders.
//
// State file: ~/.local/state/omarchy/coherence.json
// IPC: omarchy-shell coherence start <minutes, 0 = configured> | stop | toggle | remindNow | snooze <min> | status
Item {
  id: root

  property var shell: null
  property var manifest: null
  property string omarchyPath: Quickshell.env("OMARCHY_PATH") || "/usr/share/omarchy"

  readonly property string statePath: Quickshell.env("HOME") + "/.local/state/omarchy/coherence.json"

  property var state: Model.sanitizeState(null)
  readonly property var config: state.config
  property bool loaded: false
  property int clock: 0                 // bumped by the tick so bindings see "now" move

  // Session
  property bool running: false
  property real startMs: 0
  property real bpm: 6
  property real totalSec: 300
  property real t: -leadInSec           // seconds into the breathing (negative = lead-in)
  readonly property real leadInSec: 3
  readonly property int cycles: Math.round(totalSec * bpm / 60)

  readonly property int todayCount: { clock; return Model.todayCount(state, Date.now()) }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  // ---------- persistence ----------

  FileView {
    id: stateFile
    path: root.statePath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var parsed = null
      try { parsed = JSON.parse(text()) } catch (e) { parsed = null }
      var first = !root.loaded
      root.state = Model.sanitizeState(parsed)
      root.loaded = true
      // A shell restart or crash mid-session left our stay-awake on: undo it.
      if (first && !root.running && root.state.stayAwakeOwned) root.releaseStayAwake()
      root.tick()
    }
    onLoadFailed: function(error) {
      // First run: no file yet. Start the schedule from now.
      if (root.loaded) return
      root.loaded = true
      root.save(Object.assign({}, root.state, { nextDue: Date.now() + root.config.intervalMin * 60000 }))
    }
  }

  function save(next) {
    root.state = Model.sanitizeState(next)
    root.clock++
    stateFile.setText(JSON.stringify(root.state, null, 2) + "\n")
  }

  function setConfig(patch) {
    var cfg = Model.sanitizeConfig(Object.assign({}, root.config, patch || {}))
    var next = Object.assign({}, root.state, { config: cfg })
    // Turning reminders on, or changing the interval, restarts the countdown.
    if ((cfg.enabled && !root.config.enabled) || cfg.intervalMin !== root.config.intervalMin)
      next.nextDue = Date.now() + cfg.intervalMin * 60000
    next.snoozed = false
    root.save(next)
  }

  // ---------- reminders ----------

  Timer {
    interval: 30000
    running: root.loaded
    repeat: true
    triggeredOnStart: true
    onTriggered: root.tick()
  }

  function tick() {
    root.clock++
    if (!root.loaded) return
    var d = Model.decide(Date.now(), root.state, false, root.running)
    if (d.action === "wait") return
    if (d.action === "skip") { root.reschedule(d); return }
    // Due: the reminder goes out only if notifications are not silenced.
    if (!dndProbe.running) dndProbe.running = true
  }

  function reschedule(decision) {
    if (decision.reason && decision.reason !== "unscheduled")
      console.log("coherence: reminder skipped (" + decision.reason + ")")
    root.save(Object.assign({}, root.state, { nextDue: decision.nextDue, snoozed: false }))
  }

  Process {
    id: dndProbe
    command: [root.omarchyPath + "/bin/omarchy-shell", "notifications", "isDnd"]
    stdout: StdioCollector {
      id: dndOut
      waitForEnd: true
    }
    onExited: function(code) {
      var answer = String(dndOut.text || "").trim()
      // Unknown state counts as silenced: never remind when we cannot tell.
      var dnd = code !== 0 || answer !== "off"
      if (code !== 0 || (answer !== "on" && answer !== "off"))
        console.warn("coherence: could not read do-not-disturb (exit " + code + ", '" + answer + "')")
      var d = Model.decide(Date.now(), root.state, dnd, root.running)
      if (d.action === "notify") root.sendReminder()
      if (d.action !== "wait") root.reschedule(d)
    }
  }

  function sendReminder() {
    var shellBin = root.omarchyPath + "/bin/omarchy-shell"
    Quickshell.execDetached([
      root.omarchyPath + "/bin/omarchy-notification-send",
      "--app-name", strings.t("title"),
      "-g", "\u{F095B}",
      strings.t("notify.title"),
      strings.t("notify.body").arg(root.config.durationMin),
      "--action", strings.t("notify.start"), shellBin, "coherence", "start", "0",
      "--action", strings.t("notify.snooze"), shellBin, "coherence", "snooze", "15"
    ])
  }

  function snooze(minutes) {
    var m = Math.max(1, Math.min(240, Math.round(Number(minutes) || 15)))
    root.save(Object.assign({}, root.state, { nextDue: Date.now() + m * 60000, snoozed: true }))
  }

  // ---------- session ----------

  function start(minutes) {
    if (root.running) return
    var m = Number(minutes)
    var dur = isFinite(m) && m > 0 ? Math.max(1, Math.min(30, m)) : root.config.durationMin
    root.bpm = root.config.bpm
    root.totalSec = Model.sessionSec(dur, root.bpm)
    root.startMs = Date.now()
    root.t = -root.leadInSec
    root.running = true
    root.holdStayAwake()
  }

  function stop(completed) {
    if (!root.running) return
    root.running = false
    if (completed) root.save(Model.withSessionDone(root.state, Date.now(), root.config))
    root.releaseStayAwake()
    if (completed) {
      Quickshell.execDetached([
        root.omarchyPath + "/bin/omarchy-notification-send",
        "--app-name", strings.t("title"), "-g", "\u{F095B}", "-t", "5000", "--transient",
        strings.t("done.title"),
        strings.tn("done.body", root.todayCount).arg(Commons.I18n.formatNumber(root.todayCount))
      ])
    }
  }

  // ---------- stay awake ----------
  // The screensaver would start mid-session. If the user already has "stay
  // awake" on we leave it alone; otherwise we turn it on for the session and
  // off again at the end (completed, Esc, IPC stop, or after a crash).

  function holdStayAwake() {
    if (!awakeProbe.running) awakeProbe.running = true
  }

  function releaseStayAwake() {
    if (!root.state.stayAwakeOwned) return
    root.save(Object.assign({}, root.state, { stayAwakeOwned: false }))
    root.idleCommand("enable")
  }

  function idleCommand(verb) {
    Quickshell.execDetached(["bash", "-c",
      "\"$1\" idle \"$2\" >/dev/null; \"$1\" -q omarchy.indicators refresh",
      "coherence-idle", root.omarchyPath + "/bin/omarchy-shell", verb])
  }

  Process {
    id: awakeProbe
    command: [root.omarchyPath + "/bin/omarchy-shell", "idle", "status"]
    stdout: StdioCollector { id: awakeOut; waitForEnd: true }
    onExited: function(code) {
      var status = null
      try { status = JSON.parse(awakeOut.text) } catch (e) { status = null }
      if (!status) {
        console.warn("coherence: could not read idle status (exit " + code + ")")
        return
      }
      // Session already over, or the user keeps the machine awake anyway.
      if (!root.running || status.stayAwake === true) return
      root.save(Object.assign({}, root.state, { stayAwakeOwned: true }))
      root.idleCommand("disable")
    }
  }

  FrameAnimation {
    running: root.running
    onTriggered: {
      // Wall-clock driven: frame drops never stretch a breath.
      root.t = (Date.now() - root.startMs) / 1000 - root.leadInSec
      if (root.t >= root.totalSec) root.stop(true)
    }
  }

  Commons.ShellIpc {
    target: "coherence"
    function start(minutes: string): string { root.start(minutes); return root.running ? "started" : "busy" }
    function stop(): string { root.stop(false); return "stopped" }
    // Argument-free, so a Hyprland binding can call it: { ipc = "coherence.toggle" }.
    function toggle(): string {
      if (root.running) { root.stop(false); return "stopped" }
      root.start(0)
      return root.running ? "started" : "busy"
    }
    function remindNow(): string {
      root.save(Object.assign({}, root.state, { nextDue: Date.now() - 1000 }))
      root.tick()
      return "checking"
    }
    function snooze(minutes: string): string { root.snooze(minutes); return "snoozed" }
    function status(): string {
      return JSON.stringify({ running: root.running, t: root.t, totalSec: root.totalSec,
                              todayCount: root.todayCount, state: root.state })
    }
  }

  // ---------- the breathing guide ----------

  OverlayWindow {
    id: overlay
    shown: root.running
    WlrLayershell.namespace: "coherence"

    IdleInhibitor {
      window: overlay
      enabled: root.running
    }

    Item {
      id: stage
      anchors.fill: parent
      focus: true
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Escape || event.key === Qt.Key_Q) {
          root.stop(false)
          event.accepted = true
        }
      }
      Component.onCompleted: forceActiveFocus()
      Connections {
        target: root
        function onRunningChanged() { if (root.running) stage.forceActiveFocus() }
      }

      readonly property color bg: Commons.Color.background
      readonly property color fg: Commons.Color.foreground
      readonly property color accent: Commons.Color.accent
      readonly property real cx: width / 2
      readonly property real midY: height * 0.52
      readonly property real amp: height * 0.2
      readonly property real wavelength: Math.max(200, width * 0.55)
      readonly property real speed: wavelength / Model.periodSec(root.bpm)   // px per second
      readonly property real level: Model.wave(root.t, root.bpm)
      readonly property string phase: root.t < 0 ? "ready" : Model.phase(root.t, root.bpm)

      Rectangle { anchors.fill: parent; color: stage.bg }

      // One static strip of the wave, wider than the screen by two
      // wavelengths, slid left modulo one wavelength. Only x moves per frame.
      Canvas {
        id: wave
        width: stage.width + 2 * stage.wavelength
        height: stage.height
        y: 0
        x: {
          var shift = (stage.speed * root.t) % stage.wavelength
          if (shift < 0) shift += stage.wavelength
          return -stage.wavelength - shift
        }
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        Connections {
          target: root
          function onBpmChanged() { wave.requestPaint() }
          function onRunningChanged() { if (root.running) wave.requestPaint() }
        }
        Connections {
          target: Commons.Color
          function onForegroundChanged() { wave.requestPaint() }
        }
        onPaint: {
          var ctx = getContext("2d")
          ctx.reset()
          ctx.clearRect(0, 0, width, height)
          var u0 = stage.cx + stage.wavelength
          ctx.beginPath()
          for (var u = 0; u <= width; u += 2) {
            var tau = (u - u0) / stage.speed
            var yy = stage.midY - stage.amp * Model.wave(tau, root.bpm)
            if (u === 0) ctx.moveTo(u, yy); else ctx.lineTo(u, yy)
          }
          ctx.strokeStyle = Qt.rgba(stage.fg.r, stage.fg.g, stage.fg.b, 0.55)
          ctx.lineWidth = Math.max(2, Style.space(3))
          ctx.lineCap = "round"
          ctx.stroke()
        }
      }

      // The breathed part (left of the ball) fades back.
      Rectangle {
        x: 0; y: 0
        width: stage.cx
        height: stage.height
        gradient: Gradient {
          orientation: Gradient.Horizontal
          GradientStop { position: 0.0; color: Qt.rgba(stage.bg.r, stage.bg.g, stage.bg.b, 0.92) }
          GradientStop { position: 1.0; color: Qt.rgba(stage.bg.r, stage.bg.g, stage.bg.b, 0.55) }
        }
      }

      // Fixed vertical guide through the ball.
      Rectangle {
        x: stage.cx - width / 2
        y: stage.midY - stage.amp * 1.35
        width: Math.max(1, Style.space(1))
        height: stage.amp * 2.7
        color: Qt.rgba(stage.fg.r, stage.fg.g, stage.fg.b, 0.12)
      }

      // The ball: stays centred, only rides up and down the curve.
      Item {
        id: ball
        readonly property real size: Math.max(24, stage.height * 0.045)
        width: size; height: size
        x: stage.cx - size / 2
        y: stage.midY - stage.amp * stage.level - size / 2

        Rectangle {
          anchors.centerIn: parent
          width: parent.size * 2.4; height: width; radius: width / 2
          color: Qt.rgba(stage.accent.r, stage.accent.g, stage.accent.b, 0.10 + 0.08 * (stage.level + 1) / 2)
        }
        Rectangle {
          anchors.centerIn: parent
          width: parent.size * 1.5; height: width; radius: width / 2
          color: Qt.rgba(stage.accent.r, stage.accent.g, stage.accent.b, 0.22)
        }
        Rectangle {
          anchors.fill: parent
          radius: width / 2
          color: stage.accent
        }
      }

      // Phase cue
      Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: stage.midY - stage.amp - height - stage.height * 0.1
        spacing: Style.space(6)

        PlainText {
          anchors.horizontalCenter: parent.horizontalCenter
          text: stage.phase === "ready" ? strings.t("session.ready")
              : stage.phase === "in" ? strings.t("session.in") : strings.t("session.out")
          font.pixelSize: Style.font.displayLarge * 1.4
          font.bold: true
          font.letterSpacing: 2
        }
        PlainText {
          anchors.horizontalCenter: parent.horizontalCenter
          text: root.t < 0 ? Commons.I18n.formatNumber(Math.ceil(-root.t))
                           : Commons.I18n.formatNumber(Model.phaseRemaining(root.t, root.bpm))
          opacity: 0.55
          font.pixelSize: Style.font.display
        }
      }

      // Progress
      Column {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: stage.height * 0.08
        spacing: Style.space(10)

        PlainText {
          anchors.horizontalCenter: parent.horizontalCenter
          text: {
            var left = Math.max(0, Math.ceil(root.totalSec - Math.max(0, root.t)))
            var mm = Math.floor(left / 60), ss = left % 60
            return mm + ":" + (ss < 10 ? "0" : "") + ss
          }
          font.pixelSize: Style.font.display
          font.bold: true
          opacity: 0.8
        }

        Rectangle {
          anchors.horizontalCenter: parent.horizontalCenter
          width: Math.min(stage.width * 0.3, Style.space(360))
          height: Math.max(3, Style.space(4))
          radius: height / 2
          color: Qt.rgba(stage.fg.r, stage.fg.g, stage.fg.b, 0.12)
          Rectangle {
            height: parent.height
            radius: parent.radius
            color: stage.accent
            width: parent.width * Math.max(0, Math.min(1, root.t / root.totalSec))
          }
        }

        PlainText {
          anchors.horizontalCenter: parent.horizontalCenter
          text: strings.t("session.footer")
            .arg(Commons.I18n.formatNumber(Math.min(root.cycles, Math.max(0, Math.floor(root.t * root.bpm / 60)) + 1)))
            .arg(Commons.I18n.formatNumber(root.cycles))
            .arg(Commons.I18n.formatNumber(root.bpm, root.bpm % 1 ? 1 : 0))
          opacity: 0.45
          font.pixelSize: Style.font.bodySmall
        }
      }
    }
  }

  component PlainText: Text {
    textFormat: Text.PlainText
    color: Commons.Color.foreground
    font.family: Style.font.family
  }
}
