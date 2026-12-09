import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import "Typography.js" as Typography

// The switchable dictionary sources, drawn as tabs. Switching keeps the word
// on screen and asks the new source for it.
Item {
    id: root
    implicitHeight: sources.implicitHeight
    implicitWidth: sources.implicitWidth
    property color hint: "#9898a2"
    property color line: "#2a2a33"
    property color accent: theme.accent
    property bool showingAiDefinition: false
    property bool aiDefinitionAvailable: false
    property bool showAiBack: false
    property bool showAiRegenerate: false
    property bool aiRegenerateEnabled: false
    signal aiBackRequested()
    signal aiRegenerateRequested()
    signal dictionarySelected(string source)
    signal aiDefinitionSelected()

    readonly property string selectedSource: showingAiDefinition ? "ai" : backend.source

    SlidingSelection {
        id: sourceSelection
        objectName: "dictionarySourceSelection"
        color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.16)
        border.width: 1
        border.color: root.accent
        radius: selectedItem?.background?.radius ?? 0
        selectedItem: {
            const source = root.selectedSource
            for (let index = 0; index < sourceChips.count; ++index) {
                const chip = sourceChips.itemAt(index)
                if (chip?.modelData.id === source)
                    return chip
            }
            return null
        }
    }

    Flow {
        id: sources
        width: parent.width
        spacing: 8

        function focusSource(index, offset) {
            const chip = sourceChips.itemAt(index + offset)
            if (chip) {
                chip.forceActiveFocus(Qt.TabFocusReason)
                chip.clicked()
            }
        }

        ToolButton {
            visible: root.showAiBack
            width: 30
            height: 30
            padding: 4
            icon.source: "qrc:/icons/arrow-left.svg"
            icon.width: 20
            icon.height: 20
            display: AbstractButton.IconOnly
            Accessible.name: qsTr("Back to AI results")
            ClickCursor {}
            onClicked: root.aiBackRequested()
        }

        ToolButton {
            visible: root.showAiRegenerate
            enabled: root.aiRegenerateEnabled
            width: 30
            height: 30
            padding: 4
            icon.source: "qrc:/icons/update.svg"
            icon.width: 20
            icon.height: 20
            display: AbstractButton.IconOnly
            Accessible.name: qsTr("Regenerate AI definition")
            ClickCursor {}
            HoverTip {
                text: parent.Accessible.name
                visible: parent.hovered
            }
            onClicked: root.aiRegenerateRequested()
        }

        Repeater {
            id: sourceChips
            model: Array.from(backend.enabledSources).concat(root.aiDefinitionAvailable
                ? [{ id: "ai", name: qsTr("AI Definition") }] : [])

            delegate: AbstractButton {
                id: chip
                required property var modelData
                required property int index
                readonly property bool ai: modelData.id === "ai"
                readonly property real selectionCoverage: sourceSelection.coverage(chip)
                Accessible.name: text
                Accessible.selected: root.selectedSource === modelData.id
                width: label.implicitWidth + 26
                height: 30
                hoverEnabled: true
                text: modelData.name
                ClickCursor {}

                background: Rectangle {
                    radius: Math.min(8, theme.radius)
                    color: chip.hovered || chip.visualFocus ? "#1c1c22" : "transparent"
                    border.width: 1
                    border.color: root.line
                    opacity: 1 - chip.selectionCoverage

                    Behavior on color {
                        enabled: sourceSelection.motionEnabled
                        ColorAnimation { duration: 120 }
                    }
                }

                contentItem: Text {
                    id: label
                    text: chip.text
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    color: sourceSelection.foreground(chip, root.hint, root.accent)
                    font.pixelSize: Typography.scaled(13, backend.fontSizePercent, Window.window)
                }

                Keys.onLeftPressed: sources.focusSource(index, Qt.application.layoutDirection === Qt.RightToLeft ? 1 : -1)
                Keys.onRightPressed: sources.focusSource(index, Qt.application.layoutDirection === Qt.RightToLeft ? -1 : 1)
                Keys.onReturnPressed: clicked()
                onClicked: {
                    if (ai)
                        root.aiDefinitionSelected()
                    else
                        root.dictionarySelected(modelData.id)
                }
            }
        }
    }
}
