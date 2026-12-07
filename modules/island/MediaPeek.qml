import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import "../../config"
import "../../services"
import "../../components"

// Media peek: the pill grows into this card on hover while something plays.
// Round cover, a scrolling "title • artist" line, transport, and the glowing wave along the bottom edge.
Item {
    id: root
    property var tones: []
    property bool live: false                // on screen: lets the wave and the marquee run
    signal open()
    implicitHeight: 98

    readonly property string line: MediaService.artist ? MediaService.title + "  •  " + MediaService.artist : MediaService.title

    // under everything: click opens the full card, middle click plays / pauses
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        onClicked: m => m.button === Qt.MiddleButton ? MediaService.toggle() : root.open()
    }

    MediaWave {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 10; rightMargin: 10 }
        height: 30
        tones: root.tones
        live: root.live && MediaService.playing
    }

    ClippingRectangle {
        id: art
        x: 16; y: 14
        width: 62; height: 62; radius: 31
        color: Theme.surfaceHigh
        Image {
            id: artImg
            anchors.fill: parent
            source: MediaService.art
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: 128
            visible: status === Image.Ready
        }
        Glyph { anchors.centerIn: parent; visible: artImg.status !== Image.Ready; text: ""; size: 20; color: Theme.textMuted }
    }

    // title line: scrolls when it does not fit, faded at both ends
    Item {
        id: marquee
        anchors { left: art.right; leftMargin: 14; right: parent.right; rightMargin: 18; top: parent.top; topMargin: 14 }
        height: 22
        clip: true
        readonly property bool overflow: lineText.implicitWidth > width
        readonly property int gap: 48
        layer.enabled: overflow
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: fade
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }
        Row {
            id: track
            spacing: marquee.gap
            anchors.verticalCenter: parent.verticalCenter
            x: marquee.overflow ? 0 : (marquee.width - lineText.implicitWidth) / 2
            Text { id: lineText; text: root.line; color: Theme.barText
                font.family: Theme.font; font.pixelSize: Theme.fontSize + 3; font.bold: true }
            Text { visible: marquee.overflow; text: root.line; color: Theme.barText
                font.family: Theme.font; font.pixelSize: Theme.fontSize + 3; font.bold: true }
        }
        SequentialAnimation {
            running: marquee.overflow && root.live
            loops: Animation.Infinite
            onRunningChanged: if (!running) track.x = 0
            PauseAnimation { duration: 1400 }
            NumberAnimation {
                target: track; property: "x"; from: 0; to: -(lineText.implicitWidth + marquee.gap)
                duration: (lineText.implicitWidth + marquee.gap) * 28   // ~36 px/s
            }
        }
    }
    Item {
        id: fade
        width: marquee.width; height: marquee.height
        visible: false
        layer.enabled: true
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 0.1; color: "black" }
                GradientStop { position: 0.9; color: "black" }
                GradientStop { position: 1.0; color: "transparent" }
            }
        }
    }

    Row {
        anchors { top: marquee.bottom; topMargin: 4; horizontalCenter: marquee.horizontalCenter }
        spacing: 26
        IconButton { glyph: ""; size: 38; glyphSize: 19
            opacity: MediaService.player && MediaService.player.canGoPrevious ? 1 : 0.4; onClicked: MediaService.previous() }
        IconButton { glyph: MediaService.playing ? "" : ""; size: 40; glyphSize: 22; onClicked: MediaService.toggle() }
        IconButton { glyph: ""; size: 38; glyphSize: 19
            opacity: MediaService.player && MediaService.player.canGoNext ? 1 : 0.4; onClicked: MediaService.next() }
    }
}
