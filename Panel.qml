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
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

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
          iconText: root.running ? "󰓛" : "󰐊"
          text: root.running ? strings.t("panel.stop") : strings.t("panel.start").arg(root.cfg.durationMin)
          foreground: root.fg
          fontFamily: root.fontFamily
          onClicked: root.running ? root.svc.stop(false) : root.startSession()
        }

        PanelSeparator { foreground: root.fg }

        // ---------- Session ----------
        PanelSectionHeader {
          text: strings.t("panel.session")
          foreground: root.fg
          fontFamily: root.fontFamily
        }

        SettingRow {
          label: strings.t("panel.duration")
          NumberField {
            from: 1; to: 30; stepSize: 1
            value: root.cfg.durationMin
            foreground: root.fg
            fontFamily: root.fontFamily
            onModified: function(v) { root.set({ durationMin: v }) }
          }
        }

        Column {
          width: parent.width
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
              minimum: 4.5
              maximum: 7
              step: 0.5
              tickCount: 6
              value: root.cfg.bpm
              onReleased: function(v) { root.set({ bpm: v }) }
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
          label: strings.t("panel.enabled")
          ToggleSwitch {
            checked: root.cfg.enabled
            foreground: root.fg
            onToggled: root.set({ enabled: !root.cfg.enabled })
          }
        }

        SettingRow {
          label: strings.t("panel.interval")
          opacity: root.cfg.enabled ? 1 : 0.45
          NumberField {
            from: 15; to: 480; stepSize: 15
            value: root.cfg.intervalMin
            foreground: root.fg
            fontFamily: root.fontFamily
            onModified: function(v) { root.set({ intervalMin: v }) }
          }
        }

        SettingRow {
          label: strings.t("panel.from")
          opacity: root.cfg.enabled ? 1 : 0.45
          NumberField {
            from: 0; to: 23; stepSize: 1
            value: root.cfg.startHour
            foreground: root.fg
            fontFamily: root.fontFamily
            onModified: function(v) { root.set({ startHour: v }) }
          }
        }

        SettingRow {
          label: strings.t("panel.to")
          opacity: root.cfg.enabled ? 1 : 0.45
          NumberField {
            from: 1; to: 24; stepSize: 1
            value: root.cfg.endHour
            foreground: root.fg
            fontFamily: root.fontFamily
            onModified: function(v) { root.set({ endHour: v }) }
          }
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

  // Label on the left, one control on the right.
  component SettingRow: Item {
    id: row
    property string label: ""
    default property alias control: slot.data
    width: parent ? parent.width : 0
    implicitHeight: Math.max(rowLabel.implicitHeight, slot.childrenRect.height)

    PlainText {
      id: rowLabel
      text: row.label
      opacity: 0.75
      font.pixelSize: Style.font.bodySmall
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
    }
    Item {
      id: slot
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      width: childrenRect.width
      height: childrenRect.height
    }
  }

  component PlainText: Text {
    textFormat: Text.PlainText
    color: root.fg
    font.family: root.fontFamily
  }
}
