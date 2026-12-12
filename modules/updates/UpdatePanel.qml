import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../config"
import "../../services"
import "../../components"

// Software Update: pending repo / AUR / Flatpak updates, one-click upgrade, live progress and log.
PanelWindow {
    id: win
    screen: UiState.focusedScreen
    visible: UiState.updates || card.opacity > 0.01
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "cozytile-updates"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: UiState.updates ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    property string filter: "all"
    property string query: ""
    property bool showLog: false
    property bool confirmRestart: false
    readonly property var shownItems: UpdateService.items.filter(i =>
        (filter === "all" || i.source === filter) && (query === "" || i.name.toLowerCase().indexOf(query.toLowerCase()) >= 0))

    readonly property var srcColor: ({ repo: Theme.accent, aur: Theme.info, flatpak: Theme.special })
    // the panel's state: running | failed | done | empty | list
    readonly property string view: UpdateService.running ? "running"
        : UpdateService.result === "failed" ? "failed"
        : UpdateService.result === "ok" && UpdateService.count === 0 ? "done"
        : UpdateService.count === 0 ? "empty" : "list"

    function fmtSize(b) {
        if (b <= 0) return "";
        if (b < 1e6) return Math.max(1, Math.round(b / 1e3)) + " KB";
        if (b < 1e9) return (b / 1e6).toFixed(b < 1e7 ? 1 : 0) + " MB";
        return (b / 1e9).toFixed(2) + " GB";
    }
    function ago(d) {
        const s = Math.round((Date.now() - d.getTime()) / 1000);
        if (d.getTime() === 0) return "Not checked yet";
        if (s < 60) return "Checked just now";
        if (s < 3600) return "Checked " + Math.round(s / 60) + " min ago";
        return "Checked " + Math.round(s / 3600) + " h ago";
    }
    function close() { UiState.updates = false; }

    property bool shown: false
    Component.onCompleted: { shown = Qt.binding(() => UiState.updates); keys.forceActiveFocus(); if (UpdateService.count === 0) UpdateService.check(); }
    Connections {
        target: UpdateService
        function onResultChanged() { if (UpdateService.result === "failed") win.showLog = true; }
    }

    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.35); opacity: win.shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.animNormal } } }
    MouseArea { anchors.fill: parent; onClicked: win.close() }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: win.close()
    }

    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.min(740, win.width - 80); height: Math.min(620, win.height - 100)
        radius: Theme.radius + 6
        color: Theme.popupBg
        border.width: 1; border.color: Theme.border
        opacity: win.shown ? 1 : 0
        scale: win.shown ? 1 : 0.96
        Behavior on opacity { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
        MouseArea { anchors.fill: parent }
        Shadowed { target: card; z: -1 }

        // ---- header -------------------------------------------------------
        Item {
            id: header
            anchors { top: parent.top; left: parent.left; right: parent.right; margins: 22 }
            height: 52
            Rectangle {
                id: badge
                width: 48; height: 48; radius: 14
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.veil(win.view === "failed" ? Theme.bad : win.view === "done" || win.view === "empty" ? Theme.good : Theme.accent, 0.16)
                Glyph {
                    anchors.centerIn: parent; size: 20
                    text: win.view === "failed" ? "" : win.view === "done" || win.view === "empty" ? "" : ""
                    color: win.view === "failed" ? Theme.bad : win.view === "done" || win.view === "empty" ? Theme.good : Theme.accent
                    // gentle bob while downloading / installing
                    SequentialAnimation on anchors.verticalCenterOffset {
                        running: win.view === "running"; loops: Animation.Infinite
                        NumberAnimation { to: 3; duration: 600; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 0; duration: 600; easing.type: Easing.InOutSine }
                    }
                }
            }
            Column {
                anchors { left: badge.right; leftMargin: 14; verticalCenter: parent.verticalCenter; right: headerBtns.left; rightMargin: 12 }
                spacing: 3
                Text { text: "Software Update"; color: Theme.text; font.family: Theme.font; font.pixelSize: Theme.fontTitle; font.bold: true }
                Text {
                    width: parent.width; elide: Text.ElideRight
                    color: Theme.textDim; font.family: Theme.font; font.pixelSize: Theme.fontSmall + 1
                    text: UpdateService.checking ? "Checking for updates…"
                        : win.view === "running" ? "Updating " + UpdateService.stages.map(s => UpdateService.labels[s]).join(", ")
                        : UpdateService.count > 0 ? UpdateService.count + " update" + (UpdateService.count === 1 ? "" : "s") + " available"
                            + (UpdateService.downloadSize > 0 ? " · " + win.fmtSize(UpdateService.downloadSize) + " to download" : "")
                        : win.ago(UpdateService.lastCheck)
                }
            }
            Row {
                id: headerBtns
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: 6
                IconButton {
                    id: refreshBtn
                    glyph: ""; size: 32; glyphSize: 12
                    enabled: !UpdateService.checking && !UpdateService.running
                    opacity: enabled ? 1 : 0.4
                    onClicked: UpdateService.check()
                    RotationAnimator on rotation { running: UpdateService.checking; from: 0; to: 360; duration: 900; loops: Animation.Infinite
                        onRunningChanged: if (!running) refreshBtn.rotation = 0 }
                }
                IconButton { glyph: ""; size: 32; glyphSize: 12; onClicked: win.close() }
            }
        }

        // ---- status / action strip ------------------------------------------
        Rectangle {
            id: strip
            anchors { top: header.bottom; topMargin: 16; left: parent.left; right: parent.right; leftMargin: 22; rightMargin: 22 }
            radius: Theme.radius + 2
            color: Theme.surfaceAlt
            height: stripBody.implicitHeight + 28

            Column {
                id: stripBody
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
                spacing: 12

                // list: source counts + update all
                Item {
                    visible: win.view === "list"
                    width: parent.width; height: visible ? 40 : 0
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 18
                        Repeater {
                            model: ["repo", "aur", "flatpak"].filter(s => UpdateService.countOf(s) > 0)
                            delegate: Column {
                                required property string modelData
                                spacing: 1
                                Text { text: UpdateService.countOf(modelData); color: Theme.text
                                    font.family: Theme.font; font.pixelSize: Theme.fontLarge + 2; font.bold: true }
                                Row {
                                    spacing: 5
                                    Rectangle { width: 6; height: 6; radius: 3; color: win.srcColor[modelData]; anchors.verticalCenter: parent.verticalCenter }
                                    Text { text: UpdateService.labels[modelData]; color: Theme.textMuted
                                        font.family: Theme.font; font.pixelSize: Theme.fontSmall }
                                }
                            }
                        }
                    }
                    PrimaryButton {
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        label: "Update All"; glyph: ""
                        onClicked: UpdateService.update()
                    }
                }

                // running: big percentage, bar, current step, stage track
                Column {
                    visible: win.view === "running"
                    width: parent.width
                    spacing: 10
                    Item {
                        width: parent.width; height: 34
                        Text {
                            id: pct
                            anchors.verticalCenter: parent.verticalCenter
                            text: Math.round(UpdateService.progress * 100) + "%"
                            color: Theme.text; font.family: Theme.font; font.pixelSize: 26; font.bold: true
                        }
                        Text {
                            anchors { left: pct.right; leftMargin: 12; right: stageRow.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                            text: UpdateService.step; elide: Text.ElideRight
                            color: Theme.textDim; font.family: Theme.font; font.pixelSize: Theme.fontSmall + 1
                        }
                        Row {
                            id: stageRow
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            spacing: 6
                            Repeater {
                                model: UpdateService.stages
                                delegate: Rectangle {
                                    required property string modelData
                                    required property int index
                                    readonly property int at: UpdateService.stages.indexOf(UpdateService.stage)
                                    readonly property bool done: index < at
                                    readonly property bool now: index === at
                                    height: 22; width: stLbl.implicitWidth + (done ? 30 : 18); radius: 11
                                    color: now ? Theme.veil(win.srcColor[modelData], 0.18) : "transparent"
                                    border.width: 1; border.color: now ? "transparent" : Theme.border
                                    Row {
                                        anchors.centerIn: parent; spacing: 5
                                        Glyph { visible: parent.parent.done; text: ""; size: 9; color: Theme.good; anchors.verticalCenter: parent.verticalCenter }
                                        Text { id: stLbl; text: UpdateService.labels[modelData]; anchors.verticalCenter: parent.verticalCenter
                                            color: parent.parent.now ? win.srcColor[modelData] : Theme.textMuted
                                            font.family: Theme.font; font.pixelSize: Theme.fontSmall; font.bold: parent.parent.now }
                                    }
                                }
                            }
                        }
                    }
                    ProgressTrack { width: parent.width; value: UpdateService.progress }
                }

                // done / empty: all good (+ restart hint)
                Item {
                    visible: win.view === "done" || win.view === "empty"
                    width: parent.width; height: visible ? 40 : 0
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Text { text: UpdateService.restartNeeded ? "Restart to finish updating" : "Your system is up to date"
                            color: Theme.text; font.family: Theme.font; font.pixelSize: Theme.fontLarge; font.bold: true }
                        Text { color: Theme.textMuted; font.family: Theme.font; font.pixelSize: Theme.fontSmall
                            text: UpdateService.restartNeeded ? "The kernel, drivers or core libraries changed."
                                : UpdateService.updatedCount > 0 && win.view === "done" ? UpdateService.updatedCount + " packages updated · " + win.ago(UpdateService.lastCheck).toLowerCase()
                                : win.ago(UpdateService.lastCheck) }
                    }
                    PrimaryButton {
                        visible: UpdateService.restartNeeded
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        label: win.confirmRestart ? "Click to confirm" : "Restart Now"; glyph: ""
                        tone: win.confirmRestart ? Theme.bad : Theme.accent
                        onClicked: { if (!win.confirmRestart) { win.confirmRestart = true; return; } Quickshell.execDetached(["systemctl", "reboot"]); }
                    }
                }

                // failed: reason + retry
                Item {
                    visible: win.view === "failed"
                    width: parent.width; height: visible ? 40 : 0
                    Column {
                        anchors { verticalCenter: parent.verticalCenter; left: parent.left; right: retry.left; rightMargin: 12 }
                        spacing: 2
                        Text { text: UpdateService.error || "Update failed"; width: parent.width; elide: Text.ElideRight
                            color: Theme.bad; font.family: Theme.font; font.pixelSize: Theme.fontLarge; font.bold: true }
                        Text { text: "The output below shows what went wrong."
                            width: parent.width; elide: Text.ElideRight
                            color: Theme.textMuted; font.family: Theme.font; font.pixelSize: Theme.fontSmall }
                    }
                    PrimaryButton {
                        id: retry
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        label: "Try Again"; glyph: ""
                        enabled: UpdateService.count > 0
                        onClicked: UpdateService.update()
                    }
                }
            }
        }

        // ---- toolbar: filter + search + log toggle --------------------------
        Item {
            id: toolbar
            anchors { top: strip.bottom; topMargin: 14; left: parent.left; right: parent.right; leftMargin: 22; rightMargin: 22 }
            height: 30
            Segmented {
                id: seg
                visible: !win.showLog && UpdateService.count > 0
                anchors.verticalCenter: parent.verticalCenter
                height: 30
                current: win.filter
                model: [{ label: "All  " + UpdateService.count, value: "all" }].concat(
                    ["repo", "aur", "flatpak"].filter(s => UpdateService.countOf(s) > 0)
                        .map(s => ({ label: UpdateService.labels[s] + "  " + UpdateService.countOf(s), value: s })))
                onPicked: v => win.filter = v
            }
            Text {
                visible: win.showLog
                anchors.verticalCenter: parent.verticalCenter
                text: "Output"; color: Theme.textDim
                font.family: Theme.font; font.pixelSize: Theme.fontSmall + 1; font.bold: true
            }
            Row {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: 8
                TextField {
                    visible: !win.showLog && UpdateService.count > 0
                    width: 180; height: 30
                    placeholder: "Filter packages"
                    onEdited: t => win.query = t
                }
                IconButton {
                    visible: UpdateService.log.count > 0
                    label: win.showLog ? "Packages" : "Output"; glyph: win.showLog ? "" : ""
                    size: 30; glyphSize: 11; active: win.showLog
                    onClicked: win.showLog = !win.showLog
                }
            }
        }

        // ---- package list / output -------------------------------------------
        Rectangle {
            anchors { top: toolbar.bottom; topMargin: 12; bottom: footer.top; bottomMargin: 10; left: parent.left; right: parent.right; leftMargin: 22; rightMargin: 22 }
            radius: Theme.radius
            color: win.showLog ? Theme.veil(Theme.surface, 0.6) : "transparent"
            border.width: 1; border.color: Theme.border
            clip: true

            ListView {
                id: list
                visible: !win.showLog
                anchors { fill: parent; margins: 4 }
                model: win.shownItems
                boundsBehavior: Flickable.StopAtBounds
                reuseItems: true
                spacing: 1
                delegate: Rectangle {
                    required property var modelData
                    width: ListView.view.width; height: 40
                    radius: Theme.radiusSmall + 2
                    color: rowArea.containsMouse ? Theme.hover : "transparent"
                    MouseArea { id: rowArea; anchors.fill: parent; hoverEnabled: true }
                    Rectangle { id: dot; width: 7; height: 7; radius: 4; color: win.srcColor[modelData.source] ?? Theme.accent
                        anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter } }
                    Text {
                        id: nm
                        anchors { left: dot.right; leftMargin: 12; verticalCenter: parent.verticalCenter }
                        width: Math.min(implicitWidth, parent.width * 0.42)
                        text: modelData.name; elide: Text.ElideRight
                        color: Theme.text; font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: true
                    }
                    Text {
                        anchors { left: nm.right; leftMargin: 10; right: sz.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                        elide: Text.ElideMiddle
                        textFormat: Text.StyledText
                        text: (modelData.from || "") + (modelData.from === modelData.to ? "  <font color='" + Theme.textMuted + "'>new build</font>"
                              : "  <font color='" + Theme.textMuted + "'>→</font>  <font color='" + Theme.text + "'>" + modelData.to + "</font>")
                        color: Theme.textDim; font.family: Theme.fontMono; font.pixelSize: Theme.fontSmall
                    }
                    Text {
                        id: sz
                        anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                        width: 64; horizontalAlignment: Text.AlignRight
                        text: win.fmtSize(modelData.size)
                        color: Theme.textMuted; font.family: Theme.font; font.pixelSize: Theme.fontSmall
                    }
                }
            }
            Text {
                visible: !win.showLog && UpdateService.count > 0 && win.shownItems.length === 0
                anchors.centerIn: parent
                text: "No packages match “" + win.query + "”"; color: Theme.textMuted
                font.family: Theme.font; font.pixelSize: Theme.fontSmall + 1
            }
            // nothing pending: a calm empty state instead of a blank box
            Column {
                visible: !win.showLog && UpdateService.count === 0
                anchors.centerIn: parent
                spacing: 10
                Glyph { anchors.horizontalCenter: parent.horizontalCenter; text: UpdateService.checking ? "" : ""; size: 34; color: Theme.textMuted }
                Text { anchors.horizontalCenter: parent.horizontalCenter
                    text: UpdateService.checking ? "Looking for updates" : "Nothing to update"
                    color: Theme.textDim; font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: true }
                Text { anchors.horizontalCenter: parent.horizontalCenter; visible: UpdateService.failed.length > 0
                    text: "Could not check " + UpdateService.failed.map(s => UpdateService.labels[s]).join(", ") + ". Are you online?"
                    color: Theme.warn; font.family: Theme.font; font.pixelSize: Theme.fontSmall }
            }

            ListView {
                id: logView
                visible: win.showLog
                anchors { fill: parent; margins: 10 }
                model: UpdateService.log
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                // follow the tail unless the user scrolled up
                property bool follow: true
                onMovementEnded: follow = atYEnd
                onCountChanged: if (follow) Qt.callLater(positionViewAtEnd)
                onVisibleChanged: if (visible) { follow = true; Qt.callLater(positionViewAtEnd); }
                delegate: Text {
                    required property string line
                    width: ListView.view.width
                    text: line; wrapMode: Text.WrapAnywhere
                    color: /error|failed|warning/i.test(line) ? (/warning/i.test(line) ? Theme.warn : Theme.bad)
                         : line.startsWith("::") || line.startsWith("==>") ? Theme.accent : Theme.textDim
                    font.family: Theme.fontMono; font.pixelSize: Theme.fontSmall
                }
            }
        }

        // ---- footer -----------------------------------------------------------
        Text {
            id: footer
            anchors { bottom: parent.bottom; bottomMargin: 14; left: parent.left; right: parent.right; leftMargin: 24; rightMargin: 24 }
            elide: Text.ElideRight
            color: Theme.textMuted; font.family: Theme.font; font.pixelSize: Theme.fontSmall
            text: UpdateService.running ? "You can close this window. Progress stays in the island."
                : UpdateService.countOf("aur") > 0 ? "AUR packages are built from source without PKGBUILD review. Esc closes."
                : "Updates are checked every hour. Esc closes."
        }
    }

    // ---- local widgets ------------------------------------------------------
    component PrimaryButton: Rectangle {
        id: pb
        property string label: ""
        property string glyph: ""
        property color tone: Theme.accent
        signal clicked()
        implicitWidth: pbRow.implicitWidth + 32; implicitHeight: 38
        radius: 19
        color: pbArea.containsMouse ? Qt.lighter(tone, 1.08) : tone
        opacity: enabled ? 1 : 0.4
        scale: pbArea.pressed ? 0.96 : 1
        Behavior on scale { NumberAnimation { duration: 80 } }
        Behavior on color { ColorAnimation { duration: Theme.animFast } }
        Row {
            id: pbRow
            anchors.centerIn: parent; spacing: 8
            Glyph { text: pb.glyph; size: 12; color: Theme.barCap; anchors.verticalCenter: parent.verticalCenter }
            Text { text: pb.label; color: Theme.barCap; anchors.verticalCenter: parent.verticalCenter
                font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: true }
        }
        MouseArea { id: pbArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pb.clicked() }
    }
    component ProgressTrack: Rectangle {
        id: tr
        property real value: 0
        height: 6; radius: 3; color: Theme.osdTrack; clip: true
        Rectangle {
            width: tr.width * Math.max(0, Math.min(1, tr.value)); height: parent.height; radius: 3; color: Theme.accent
            Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
        }
    }
}
