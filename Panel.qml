import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Bar icon + settings panel for cardiac coherence. All state and the
// reminder schedule live in Service.qml (one per shell); this widget only
// reads it and sends changes, so several bars never double the reminders.
Panel {
  id: root
  moduleName: "io.github.percil.coherence"
  ipcTarget: "io.github.percil.coherence"

  property var svc: null
  readonly property var cfg: svc ? svc.config : Model.DEFAULTS
  readonly property bool running: svc ? svc.running : false

  readonly property color fg: bar ? bar.foreground : Commons.Color.foreground
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  function resolveService() {
    if (svc) return
    var api = root.bar ? root.bar.shell : null
    if (api && typeof api.serviceFor === "function") svc = api.serviceFor("io.github.percil.coherence")
  }

  Timer {
    interval: 1000
    running: !root.svc
    repeat: true
    triggeredOnStart: true
    onTriggered: root.resolveService()
  }

  function hhmm(ms) {
    return new Date(ms).toLocaleTimeString(Qt.locale(Commons.I18n.formatLocale), "HH:mm")
  }

  readonly property string statusLine: {
    if (!svc) return ""
    svc.clock
    if (running) return strings.t("panel.running")
    if (!cfg.enabled) return strings.t("panel.off")
    if (!svc.state.nextDue) return ""
    return strings.t(svc.state.snoozed ? "panel.nextSnoozed" : "panel.next").arg(hhmm(svc.state.nextDue))
  }

  function set(patch) { if (svc) svc.setConfig(patch) }

  function startSession() {
    root.close()
    if (svc) svc.start(cfg.durationMin)
  }

  function startOrStop() {
    if (!svc) return
    if (running) svc.stop(false)
    else startSession()
  }

  // ---------- keyboard cursor ----------
  // j/k (or Up/Down) walk the rows, h/l (or Left/Right) adjust the row under
  // the cursor, Enter/Space presses the button, flips the switch or types
  // into a number field. Mouse hover moves the same cursor, so there is only
  // ever one highlight. S starts or stops a session from anywhere.
  property bool cursorActive: false
  property string cursorRow: "action"
  readonly property var cursorRows: ["action", "durationMin", "bpm", "enabled", "intervalMin", "startHour", "endHour"]
  // The number field being typed into, if any: keys go to it, not the cursor.
  property string editingRow: ""
  signal editRequested(string rowKey)

  function setCursor(key) {
    cursorActive = true
    cursorRow = key
  }

  function moveCursor(dy) {
    var i = cursorRows.indexOf(cursorRow)
    if (i < 0) i = 0
    cursorRow = cursorRows[Math.max(0, Math.min(cursorRows.length - 1, i + dy))]
  }

  function adjustCursor(dx) {
    if (cursorRow === "enabled") {
      if (cfg.enabled !== (dx > 0)) set({ enabled: dx > 0 })
      return
    }
    var patch = Model.stepConfig(cfg, cursorRow, dx)
    if (patch) set(patch)
  }

  function activateCursor() {
    switch (cursorRow) {
    case "action": startOrStop(); break
    case "enabled": set({ enabled: !cfg.enabled }); break
    case "bpm": break
    default: editRequested(cursorRow)
    }
  }

  // Hand the keyboard back to the cursor after typing into a field.
  function finishEditing() {
    editingRow = ""
    if (panel.loadedContent) panel.loadedContent.forceActiveFocus()
  }

  onOpenedChanged: {
    if (!opened) return
    cursorActive = false
    cursorRow = "action"
    editingRow = ""
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "\u{F095B}"
    active: root.running
    tooltipText: root.statusLine ? strings.t("tooltip").arg(root.statusLine) : strings.t("title")
    onPressed: function(b) {
      if (b === Qt.MiddleButton) root.startSession()
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(340))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: PanelKeyCatcher {
      anchors.fill: parent
      implicitHeight: column.implicitHeight
      blocked: root.editingRow !== ""
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onMoveRequested: function(dx, dy) {
        if (!root.cursorActive) { root.cursorActive = true; return }
        if (dy !== 0) root.moveCursor(dy)
        else if (dx !== 0) root.adjustCursor(dx)
      }
      // Enter on a freshly opened panel starts a session: the cursor rests
      // on the start button until it moves.
      onActivateRequested: {
        root.cursorActive = true
        root.activateCursor()
      }
      onTextKey: function(t) { if (t === "s" || t === "S") root.startOrStop() }

      Column {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Style.space(12)

        // ---------- Hero ----------
        Item {
          width: parent.width
          implicitHeight: Math.max(heroIcon.implicitHeight, heroLabels.implicitHeight)

          PlainText {
            id: heroIcon
            text: "\u{F095B}"
            font.pixelSize: Style.font.display
            color: root.running ? Commons.Color.accent : root.fg
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
          }

          Column {
            id: heroLabels
            anchors.left: heroIcon.right
            anchors.leftMargin: Style.space(14)
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(2)

            PlainText {
              width: parent.width
              text: strings.t("title")
              font.pixelSize: Style.font.title
              font.bold: true
              elide: Text.ElideRight
            }
            PlainText {
              width: parent.width
              text: root.statusLine
              visible: text !== ""
              opacity: 0.7
              font.pixelSize: Style.font.caption
              elide: Text.ElideRight
            }
            PlainText {
              width: parent.width
              text: root.svc ? strings.tn("panel.today", root.svc.todayCount).arg(Commons.I18n.formatNumber(root.svc.todayCount)) : ""
              visible: text !== ""
              opacity: 0.5
              font.pixelSize: Style.font.caption
            }
          }
        }

        Button {
          width: parent.width
          bordered: true
          enabled: !!root.svc
          hasCursor: root.cursorActive && root.cursorRow === "action"
          onHovered: function(h) { if (h) root.setCursor("action") }
          iconText: root.running ? "󰓛" : "󰐊"
          text: root.running ? strings.t("panel.stop") : strings.t("panel.start").arg(root.cfg.durationMin)
          foreground: root.fg
          fontFamily: root.fontFamily
          onClicked: root.startOrStop()
        }

        PanelSeparator { foreground: root.fg }

        // ---------- Session ----------
        PanelSectionHeader {
          text: strings.t("panel.session")
          foreground: root.fg
          fontFamily: root.fontFamily
        }

        NumberRow {
          rowKey: "durationMin"
          label: strings.t("panel.duration")
        }

        CursorSurface {
          id: rhythmBlock
          width: parent.width
          implicitHeight: rhythmColumn.implicitHeight + root.rowInset * 2
          foreground: root.fg
          hasCursor: root.cursorActive && root.cursorRow === "bpm"

          HoverHandler {
            onHoveredChanged: if (hovered) root.setCursor("bpm")
          }

          Column {
            id: rhythmColumn
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: root.rowInset
            anchors.rightMargin: root.rowInset
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(6)

            Item {
              width: parent.width
              implicitHeight: rhythmLabel.implicitHeight
              PlainText {
                id: rhythmLabel
                text: strings.t("panel.rhythm")
                opacity: 0.75
                font.pixelSize: Style.font.bodySmall
              }
              PlainText {
                anchors.right: parent.right
                text: strings.t("panel.rhythmValue")
                  .arg(Commons.I18n.formatNumber(bpmSlider.liveValue, bpmSlider.liveValue % 1 ? 1 : 0))
                  .arg(Commons.I18n.formatNumber(30 / bpmSlider.liveValue, (30 / bpmSlider.liveValue) % 1 ? 1 : 0))
                font.pixelSize: Style.font.bodySmall
                font.bold: true
              }
            }

            Item {
              width: parent.width
              implicitHeight: Style.space(24)
              PanelSlider {
                id: bpmSlider
                bar: root.bar
                anchors.fill: parent
                anchors.leftMargin: Style.space(6)
                anchors.rightMargin: Style.space(6)
                minimum: Model.LIMITS.bpm[0]
                maximum: Model.LIMITS.bpm[1]
                step: Model.STEPS.bpm
                tickCount: 6
                value: root.cfg.bpm
                onReleased: function(v) { root.set({ bpm: v }) }
              }
            }
          }
        }

        PanelSeparator { foreground: root.fg }

        // ---------- Reminders ----------
        PanelSectionHeader {
          text: strings.t("panel.reminders")
          foreground: root.fg
          fontFamily: root.fontFamily
        }

        SettingRow {
          rowKey: "enabled"
          label: strings.t("panel.enabled")
          clickable: true
          onActivated: root.set({ enabled: !root.cfg.enabled })
          // The row owns the click and the cursor, so the switch only shows.
          ToggleSwitch {
            checked: root.cfg.enabled
            interactive: false
            foreground: root.fg
          }
        }

        NumberRow {
          rowKey: "intervalMin"
          label: strings.t("panel.interval")
          dimmed: !root.cfg.enabled
        }

        NumberRow {
          rowKey: "startHour"
          label: strings.t("panel.from")
          dimmed: !root.cfg.enabled
        }

        NumberRow {
          rowKey: "endHour"
          label: strings.t("panel.to")
          dimmed: !root.cfg.enabled
        }

        PlainText {
          width: parent.width
          text: strings.t("panel.dndNote")
          wrapMode: Text.WordWrap
          opacity: 0.45
          font.pixelSize: Style.font.caption
        }
      }
    }
  }

  readonly property int rowInset: Style.space(6)

  // Label on the left, one control on the right. The whole row is the
  // keyboard cursor target, highlighted the same way under the mouse.
  component SettingRow: CursorSurface {
    id: row
    property string rowKey: ""
    property string label: ""
    property bool clickable: false
    property bool dimmed: false
    default property alias control: slot.data
    signal activated()

    width: parent ? parent.width : 0
    implicitHeight: Math.max(rowLabel.implicitHeight, slot.childrenRect.height) + root.rowInset
    foreground: root.fg
    hasCursor: root.cursorActive && root.cursorRow === rowKey

    MouseArea {
      anchors.fill: parent
      enabled: row.clickable
      cursorShape: row.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
      onClicked: row.activated()
    }

    HoverHandler {
      onHoveredChanged: if (hovered) root.setCursor(row.rowKey)
    }

    PlainText {
      id: rowLabel
      text: row.label
      opacity: row.dimmed ? 0.35 : 0.75
      font.pixelSize: Style.font.bodySmall
      anchors.left: parent.left
      anchors.leftMargin: root.rowInset
      anchors.verticalCenter: parent.verticalCenter
    }
    Item {
      id: slot
      opacity: row.dimmed ? 0.45 : 1
      anchors.right: parent.right
      anchors.rightMargin: root.rowInset
      anchors.verticalCenter: parent.verticalCenter
      width: childrenRect.width
      height: childrenRect.height
    }
  }

  // A whole-number setting: limits and step come from Model.js, so the
  // field's arrows, typing and the keyboard cursor all agree.
  component NumberRow: SettingRow {
    id: numRow

    NumberField {
      id: numField
      value: root.cfg[numRow.rowKey]
      from: Model.LIMITS[numRow.rowKey][0]
      to: Model.LIMITS[numRow.rowKey][1]
      stepSize: Model.STEPS[numRow.rowKey]
      foreground: root.fg
      fontFamily: root.fontFamily
      hasCursor: numRow.hasCursor
      onModified: function(v) {
        var patch = {}
        patch[numRow.rowKey] = v
        root.set(patch)
      }

      // Typing or a click on an arrow writes the SpinBox's value directly,
      // which would cut it loose from the config; keep it bound.
      Binding {
        target: numField.field
        property: "value"
        value: root.cfg[numRow.rowKey]
      }

      // While the field has the keyboard, Enter, Esc or Tab gives it back
      // to the cursor (the SpinBox commits what was typed as it loses focus).
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Escape
            || event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
          root.setCursor(numRow.rowKey)
          root.finishEditing()
          event.accepted = true
        }
      }

      Connections {
        target: numField.field
        function onActiveFocusChanged() {
          if (numField.field.activeFocus) root.editingRow = numRow.rowKey
          else if (root.editingRow === numRow.rowKey) root.editingRow = ""
        }
      }

      Connections {
        target: root
        function onEditRequested(key) {
          if (key !== numRow.rowKey) return
          numField.field.forceActiveFocus()
          numField.field.contentItem.selectAll()
        }
      }
    }
  }

  component PlainText: Text {
    textFormat: Text.PlainText
    color: root.fg
    font.family: root.fontFamily
  }
}
