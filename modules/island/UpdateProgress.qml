import QtQuick
import "../../config"
import "../../services"
import "../../components"

// Running system update in the expanded island: percentage, current step, bar. Click opens Software Update.
Item {
    id: root
    implicitWidth: 428
    implicitHeight: col.implicitHeight

    Column {
        id: col
        width: parent.width
        spacing: 8
        Item {
            width: parent.width; height: 34
            Glyph { id: ic; text: ""; size: 14; color: Theme.accent; width: 20; anchors.verticalCenter: parent.verticalCenter }
            Column {
                anchors { left: ic.right; leftMargin: 8; right: pct.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                Text { text: "Updating " + (UpdateService.labels[UpdateService.stage] || "system"); color: Theme.text
                    font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: true }
                Text { width: parent.width; text: UpdateService.step; elide: Text.ElideRight; color: Theme.textMuted
                    font.family: Theme.font; font.pixelSize: Theme.fontSmall }
            }
            Text { id: pct; anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                text: Math.round(UpdateService.progress * 100) + "%"; color: Theme.text
                font.family: Theme.font; font.pixelSize: Theme.fontTitle; font.bold: true }
        }
        Rectangle {
            width: parent.width; height: 5; radius: 3; color: Theme.osdTrack
            Rectangle { width: parent.width * UpdateService.progress; height: parent.height; radius: 3; color: Theme.accent
                Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } } }
        }
    }
    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { UiState.closeAll(); UiState.updates = true; } }
}
