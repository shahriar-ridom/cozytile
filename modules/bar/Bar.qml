import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../config"
import "../../components"
import "../audio"
import "../../services"

PanelWindow {
    id: win

    anchors { top: true; left: true; right: true }
    margins { top: 0; left: Theme.barOriginX; right: Theme.barOriginX }
    implicitHeight: Theme.barMarginTop + Theme.barHeight + Theme.barPad
    // floating style: three detached pills (left / island / right) instead of one full-width bar
    readonly property bool floating: Settings.barStyle === "islands"
    mask: Region { item: win.floating ? leftPill : bar; regions: [ Region { item: rightPill } ] }
    exclusiveZone: Theme.barMarginTop + Theme.barHeight + Theme.barMarginBottom
    color: "transparent"
    WlrLayershell.namespace: "cozytile-bar"
    WlrLayershell.layer: WlrLayer.Top

    // Responsive levels: shed optional pieces as the bar narrows.
    readonly property int w: width - 2 * Theme.barPad
    readonly property bool wide: w >= 1500      // + network and temperature
    readonly property bool medium: w >= 1150    // + search cap, CPU/RAM
    readonly property int islandMax: Math.round(Math.max(200, Math.min(Theme.islandMaxWidth, w * 0.28)))

    // room for the global menu: from the end of the Search cap to the island, minus its own padding
    readonly property real menuBudget: Math.max(60, (win.w - win.islandMax) / 2 - 16 - 2 * menuSeg.padding
        - (logoSeg.width + 4 + wsSeg.width + (leftSlash.visible ? leftSlash.width : 0) + (searchSeg.visible ? searchSeg.width : 0)))

    Item {
        id: bar
        anchors { top: parent.top; left: parent.left; right: parent.right; topMargin: Theme.barMarginTop; leftMargin: Theme.barPad; rightMargin: Theme.barPad }
        height: Theme.barHeight

        // Base tone, full width. Caps sit on top of it.
        Rectangle {
            id: base
            anchors.fill: parent
            radius: Theme.barRadius
            color: Theme.barMidFill
            visible: !win.floating
            Behavior on color { ColorAnimation { duration: Theme.animNormal } }
        }
        Shadowed { target: base; z: -1; visible: !win.floating }

        // floating style: one rounded pill behind each side; the island window is the middle one
        Rectangle {
            id: leftPill
            visible: win.floating
            x: left.x; width: left.width; height: parent.height
            radius: Theme.barRadius
            color: Theme.barCapFill
            Behavior on color { ColorAnimation { duration: Theme.animNormal } }
            Shadowed { target: leftPill; z: -1 }
        }
        Rectangle {
            id: rightPill
            visible: win.floating
            x: right.x; width: right.width; height: parent.height
            radius: Theme.barRadius
            color: Theme.barCapFill
            Behavior on color { ColorAnimation { duration: Theme.animNormal } }
            Shadowed { target: rightPill; z: -1 }
        }

        // ---- left -------------------------------------------------------
        Row {
            id: left
            anchors.left: parent.left
            height: parent.height
            Segment {
                id: logoSeg
                leftEdge: win.floating ? "none" : "round"; rightEdge: win.floating ? "none" : "curve"; padding: 14
                tone: win.floating ? "transparent" : Theme.barCapFill
                Item {
                    width: 18; height: Theme.barHeight
                    LogoMark { anchors.centerIn: parent }
                    HoverArea {
                        anchors.fill: parent; anchors.margins: -6; highlight: false
                        onClicked: m => m.button === Qt.RightButton ? UiState.toggle("power")
                                 : m.button === Qt.MiddleButton ? UiState.toggle("wallpaper")
                                 : UiState.toggleLogoMenu(logoSeg.mapToItem(null, 0, 0).x + Theme.barOriginX)
                    }
                }
            }
            Item { width: 4; height: 1 }
            Segment {
                id: wsSeg
                tone: win.floating ? "transparent" : Theme.barMidFill; padding: 6
                WorkspaceIndicator { screen: win.screen; anchors.verticalCenter: parent.verticalCenter }
            }
            Slash { id: leftSlash; visible: win.medium && !win.floating }
            // Search cap: dark piece with S-curved ends, drops a search field beneath it
            Segment {
                id: searchSeg
                visible: win.medium
                leftEdge: win.floating ? "none" : "curve"; rightEdge: win.floating ? "none" : "curve"; padding: 14
                tone: win.floating ? "transparent" : Theme.barCapFill
                Item {
                    id: searchCap
                    width: searchRow.implicitWidth; height: Theme.barHeight
                    Row {
                        id: searchRow; anchors.centerIn: parent; spacing: 8
                        Glyph { text: "\uf002"; color: Theme.barTextDim; anchors.verticalCenter: parent.verticalCenter }
                        Text { text: "Search"; color: Theme.barText; anchors.verticalCenter: parent.verticalCenter
                            font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: true }
                    }
                    HoverArea { anchors.fill: parent; anchors.margins: -6; highlight: false; onClicked: UiState.toggleSearch(searchCap.mapToItem(null, -14, 0).x + Theme.barOriginX) }
                }
            }
            // macOS-style global menu: the focused app's own menus
            Segment {
                id: menuSeg
                visible: Settings.globalMenu && win.medium && GlobalMenuService.hasMenu
                tone: win.floating ? "transparent" : Theme.barMidFill; padding: 6
                GlobalMenu { maxWidth: win.menuBudget; anchors.verticalCenter: parent.verticalCenter }
            }
        }

        // ---- centre: active window title ---------------------------------
        WindowTitle {
            visible: Settings.showWindowTitle && win.medium && !win.floating
            anchors.verticalCenter: parent.verticalCenter
            x: left.width + 18
            width: Math.max(0, (win.w - win.islandMax) / 2 - 14 - x)
        }

        // ---- right ------------------------------------------------------
        Row {
            id: right
            anchors.right: parent.right
            height: parent.height
            Segment {
                visible: tray.hasItems
                leftEdge: win.floating ? "none" : "curve"; rightEdge: win.floating ? "none" : "curve"; padding: 12
                tone: win.floating ? "transparent" : Theme.barCapFill
                SystemTray { id: tray; anchors.verticalCenter: parent.verticalCenter }
            }
            Segment {
                tone: win.floating ? "transparent" : Theme.barMidFill; padding: 4
                SystemStats { visible: win.medium; showTemp: win.wide }
                Slash { visible: win.medium }
                NetworkItem { visible: win.wide; width: visible ? implicitWidth : 0 }
                Slash { visible: win.wide }
                AudioWidget { onOpenPicker: UiState.toggle("audioPicker") }
                Slash { visible: BatteryService.present }
                BatteryItem {}
                Slash { visible: updItem.visible }
                StatItem {
                    id: updItem
                    visible: UpdateService.count > 0 || UpdateService.running
                    width: visible ? implicitWidth : 0
                    icon: "\uf019"
                    iconColor: UpdateService.running ? Theme.accent : Theme.barTextDim
                    value: UpdateService.running ? Math.round(UpdateService.progress * 100) + "%" : UpdateService.count
                    onClicked: UiState.toggle("updates")
                }
            }
            Segment {
                leftEdge: win.floating ? "none" : "curve"; rightEdge: win.floating ? "none" : "round"; padding: 10
                tone: win.floating ? "transparent" : Theme.barCapFill
                Clock {}
            }
        }
    }
}
