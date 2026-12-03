import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import "Typography.js" as Typography

// The switchable dictionary sources, drawn as tabs. Switching keeps the word
// on screen and asks the new source for it.
Flow {
    id: root
    spacing: 8
    property color hint: theme.tintedGray("#9898a2", theme.accent)
    property color line: theme.tintedGray("#2a2a33", theme.accent)
    property color accent: theme.accent

    Repeater {
        model: backend.sources

        delegate: Rectangle {
            id: chip
            readonly property bool active: backend.source === modelData.id
            width: label.implicitWidth + 26
            height: 30
            radius: Math.min(8, theme.radius)
            color: active ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.16)
                 : chipMouse.containsMouse ? theme.tintedGray("#1c1c22", theme.accent) : "transparent"
            border.width: 1
            border.color: active ? root.accent : root.line

            Text {
                id: label
                anchors.centerIn: parent
                text: modelData.name
                color: chip.active ? root.accent : root.hint
                font.pixelSize: Typography.scaled(13, backend.fontSizePercent, Window.window)
            }

            MouseArea {
                id: chipMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: backend.source = modelData.id
            }
        }
    }
}
