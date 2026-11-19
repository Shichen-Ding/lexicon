import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material

// Every shortcut in one place, over the window. Click anywhere or press Esc
// to go back.
Item {
    id: root
    property color foreground: "#e9e9ec"
    property color hint: "#9898a2"
    property color surface: "#17171b"
    property color line: "#2a2a33"

    readonly property var rows: [
        { keys: "Enter", text: qsTr("Search") },
        { keys: "Ctrl+L  /", text: qsTr("Focus the search bar") },
        { keys: "Ctrl+1 … 3", text: qsTr("Switch dictionary") },
        { keys: "↑ ↓", text: qsTr("Move between suggestions") },
        { keys: "Esc", text: qsTr("Leave the search bar") },
        { keys: "R", text: qsTr("Retry") },
        { keys: "?", text: qsTr("Show shortcuts") },
        { keys: "Q  Ctrl+Q", text: qsTr("Quit") }
    ]

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0.02, 0.02, 0.03, 0.82)

        MouseArea {
            anchors.fill: parent
            onClicked: root.visible = false
        }
    }

    Rectangle {
        id: card
        width: Math.min(parent.width - 56, 480)
        implicitHeight: column.implicitHeight + 48
        anchors.centerIn: parent
        radius: Math.min(12, theme.radius)
        color: root.surface
        border.width: 1
        border.color: root.line

        // Clicks inside the card must not fall through to the backdrop.
        MouseArea {
            anchors.fill: parent
        }

        Column {
            id: column
            x: 24
            y: 24
            width: parent.width - 48
            spacing: 18

            Item {
                width: parent.width
                height: title.implicitHeight

                Text {
                    id: title
                    text: qsTr("Shortcuts")
                    color: root.foreground
                    font.pixelSize: 20
                    font.weight: Font.DemiBold
                }

                Text {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Esc"
                    color: root.hint
                    font.pixelSize: 12
                }
            }

            Repeater {
                model: root.rows

                delegate: Item {
                    width: column.width
                    height: Math.max(key.implicitHeight, label.implicitHeight)

                    Rectangle {
                        id: key
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: keyText.implicitWidth + 16
                        height: 24
                        radius: Math.min(4, theme.radius)
                        color: "#202028"
                        border.width: 1
                        border.color: root.line

                        Text {
                            id: keyText
                            anchors.centerIn: parent
                            text: modelData.keys
                            color: root.foreground
                            font.pixelSize: 12
                        }
                    }

                    Text {
                        id: label
                        anchors.left: key.right
                        anchors.leftMargin: 16
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.text
                        color: root.hint
                        font.pixelSize: 14
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
