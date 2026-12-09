import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: panel
    spacing: 6
    property string recording: ""
    property string feedback: ""
    property string feedbackAction: ""

    onVisibleChanged: {
        if (!visible) {
            recording = ""
            feedback = ""
        }
    }

    Repeater {
        model: [
            { action: "search", label: qsTr("Search") },
            { action: "focusSearch", label: qsTr("Focus the search bar") },
            { action: "previousSuggestion", label: qsTr("Previous suggestion or Wordbook word") },
            { action: "nextSuggestion", label: qsTr("Next suggestion or Wordbook word") },
            { action: "leaveSearch", label: qsTr("Close suggestions or leave search") },
            { action: "dictionary1", label: qsTr("Switch to %1").arg(backend.sources[0].name) },
            { action: "dictionary2", label: qsTr("Switch to %1").arg(backend.sources[1].name) },
            { action: "dictionary3", label: qsTr("Switch to %1").arg(backend.sources[2].name) },
            { action: "dictionary4", label: qsTr("Switch to %1").arg(backend.sources[3].name) },
            { action: "retry", label: qsTr("Retry") },
            { action: "shortcuts", label: qsTr("Show shortcuts") },
            { action: "quit", label: qsTr("Quit") }
        ]

        GridLayout {
            id: bindingRow
            required property var modelData
            Layout.fillWidth: true
            columns: panel.width < 250 ? 1 : 2
            rowSpacing: 0

            Label {
                Layout.fillWidth: true
                text: bindingRow.modelData.label
                wrapMode: Text.Wrap
            }

            Button {
                ClickCursor {}
                id: recordButton
                readonly property string bindingAction: bindingRow.modelData.action
                readonly property bool recording: panel.recording === bindingAction
                text: recording ? qsTr("Press keys…") : backend.shortcuts[bindingAction].join(" / ")
                Accessible.name: qsTr("%1 shortcut: %2").arg(bindingRow.modelData.label).arg(text)

                onClicked: {
                    panel.feedback = ""
                    panel.feedbackAction = bindingAction
                    panel.recording = recording ? "" : bindingAction
                    if (recording)
                        forceActiveFocus()
                }
                onActiveFocusChanged: {
                    if (!activeFocus && recording)
                        panel.recording = ""
                }
                Keys.onShortcutOverride: (event) => { event.accepted = recording }
                Keys.onPressed: (event) => {
                    if (!recording)
                        return
                    event.accepted = true
                    if (event.isAutoRepeat)
                        return
                    const key = backend.shortcutKey(event.key, event.modifiers)
                    if (!key.length)
                        return
                    panel.feedback = backend.setShortcut(bindingAction, key)
                    if (!panel.feedback.length)
                        panel.recording = ""
                }
            }

            Label {
                Layout.fillWidth: true
                Layout.columnSpan: bindingRow.columns
                visible: panel.feedbackAction === bindingRow.modelData.action && text.length > 0
                text: panel.feedback
                wrapMode: Text.Wrap
            }
        }
    }

    Label {
        Layout.fillWidth: true
        visible: !panel.feedbackAction.length && text.length > 0
        text: panel.feedback
        wrapMode: Text.Wrap
    }

    Button {
        ClickCursor {}
        text: qsTr("Reset shortcuts")
        onClicked: {
            panel.recording = ""
            panel.feedbackAction = ""
            panel.feedback = backend.resetShortcuts()
        }
    }
}
