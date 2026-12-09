import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import "Typography.js" as Typography

Item {
    id: root
    objectName: "searchBar"
    implicitHeight: bar.height
    property alias field: input
    property bool compact: false
    property int maximumSuggestionsHeight: 212
    property int highlighted: -1
    property color foreground: "#e9e9ec"
    property color hint: "#9898a2"
    property color surface: "#17171b"
    property color line: "#2a2a33"
    property color accent: theme.accent

    signal searchRequested(string word)
    signal searchCleared()

    readonly property bool suggestionsOpen: backend.suggestions.length > 0 && input.activeFocus

    function focusField() {
        input.forceActiveFocus()
        input.selectAll()
    }

    function releaseFocusAt(item, position) {
        if (input.activeFocus && !bar.contains(bar.mapFromItem(item, position))
                && !(panel.visible && panel.contains(panel.mapFromItem(item, position))))
            input.focus = false
    }

    function setText(text) {
        input.text = text
    }

    function clearField() {
        input.clear()
        root.highlighted = -1
        root.searchCleared()
        input.forceActiveFocus()
    }

    function submit(text) {
        const word = (text || "").trim()
        if (word.length === 0)
            return
        highlighted = -1
        backend.clearSuggestions()
        root.searchRequested(word)
    }

    Connections {
        target: backend
        function onSuggestionsChanged() {
            root.highlighted = -1
        }
    }

    Rectangle {
        id: bar
        width: parent.width
        height: root.compact ? 44 : 52
        radius: Math.min(12, theme.radius)
        color: root.surface
        border.width: 1
        border.color: input.activeFocus ? root.accent : root.line

        Canvas {
            id: magnifier
            width: 19
            height: 19
            anchors.left: parent.left
            anchors.leftMargin: 16
            anchors.verticalCenter: parent.verticalCenter

            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                ctx.strokeStyle = root.hint
                ctx.lineWidth = 1.7
                ctx.beginPath()
                ctx.arc(7.2, 7.2, 5.2, 0, Math.PI * 2)
                ctx.moveTo(11.2, 11.2)
                ctx.lineTo(16, 16)
                ctx.stroke()
            }

            Connections {
                target: root
                function onHintChanged() { magnifier.requestPaint() }
            }
        }

        Text {
            id: prefix
            anchors.left: magnifier.right
            anchors.leftMargin: 12
            anchors.baseline: input.baseline
            visible: !root.compact
            text: qsTr("define")
            color: root.hint
            font.pixelSize: Typography.scaled(17, backend.fontSizePercent, Window.window)
        }

        TextField {
            id: input
            font.family: lexiconTextFamily
            anchors.left: root.compact ? magnifier.right : prefix.right
            anchors.leftMargin: root.compact ? 12 : 8
            anchors.right: clearButton.visible ? clearButton.left : parent.right
            anchors.rightMargin: clearButton.visible ? 4 : 14
            anchors.verticalCenter: parent.verticalCenter
            background: null
            // The Material style keeps its own 16px side padding even when
            // padding is 0, which would push the text away from the hint.
            leftPadding: 0
            rightPadding: 0
            topPadding: 0
            bottomPadding: 0
            font.pixelSize: Typography.scaled(17, backend.fontSizePercent, Window.window)
            color: root.foreground
            selectByMouse: true
            selectionColor: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.5)
            selectedTextColor: "white"

            onTextEdited: {
                if (text.trim().length)
                    backend.updateSuggestions(text)
                else
                    root.searchCleared()
            }
            onActiveFocusChanged: {
                if (!activeFocus)
                    backend.clearSuggestions()
            }

            Keys.onPressed: (event) => {
                const key = backend.shortcutKey(event.key, event.modifiers)
                const shortcuts = backend.shortcuts
                if (shortcuts.nextSuggestion.includes(key)) {
                    if (backend.suggestions.length > 0)
                        root.highlighted = Math.min(root.highlighted + 1, backend.suggestions.length - 1)
                    Qt.callLater(suggestionList.reveal.showItem)
                    event.accepted = true
                } else if (shortcuts.previousSuggestion.includes(key)) {
                    if (backend.suggestions.length > 0)
                        root.highlighted = Math.max(root.highlighted - 1, 0)
                    Qt.callLater(suggestionList.reveal.showItem)
                    event.accepted = true
                } else if (shortcuts.search.includes(key)) {
                    const word = root.highlighted >= 0 && root.highlighted < backend.suggestions.length
                               ? backend.suggestions[root.highlighted]
                               : input.text
                    root.submit(word)
                    event.accepted = true
                } else if (shortcuts.leaveSearch.includes(key)) {
                    if (root.suggestionsOpen) {
                        backend.clearSuggestions()
                        root.highlighted = -1
                    } else if (input.text.length > 0) {
                        root.clearField()
                    } else {
                        input.focus = false
                    }
                    event.accepted = true
                }
            }
        }

        ToolButton {
            ClickCursor {}
            id: clearButton
            objectName: "clearSearchButton"
            anchors.right: parent.right
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            width: 32
            height: 32
            visible: input.text.length > 0
            focusPolicy: Qt.TabFocus
            display: AbstractButton.IconOnly
            icon.source: "qrc:/icons/clear.svg"
            icon.width: 16
            icon.height: 16
            Accessible.name: qsTr("Clear search")
            HoverTip {
                text: parent.Accessible.name
                visible: parent.hovered
            }
            onClicked: root.clearField()
        }

        // The hint is a plain Text instead of placeholderText because the
        // Material style floats a placeholder above the field as a label.
        Text {
            anchors.left: input.left
            anchors.baseline: input.baseline
            visible: input.text.length === 0
            text: qsTr("a word")
            color: root.hint
            font.pixelSize: Typography.scaled(17, backend.fontSizePercent, Window.window)
        }
    }

    // The suggestions float over the results instead of pushing them down,
    // like a search engine's list.
    Rectangle {
        id: panel
        anchors.top: bar.bottom
        anchors.topMargin: 6
        width: bar.width
        height: visible ? Math.min(root.maximumSuggestionsHeight, Math.min(backend.suggestions.length, 6) * 34 + 8) : 0
        visible: root.suggestionsOpen && root.maximumSuggestionsHeight >= 42
        z: 50
        radius: Math.min(10, theme.radius)
        color: root.surface
        border.width: 1
        border.color: root.line

        NavigableList {
            id: suggestionList
            anchors.fill: parent
            anchors.margins: 4
            clip: true
            model: backend.suggestions
            currentIndex: root.highlighted


            delegate: Rectangle {
                width: ListView.view ? ListView.view.width : 0
                height: 34
                radius: Math.min(5, theme.radius)
                color: root.highlighted === index
                       ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.18)
                       : suggestionMouse.containsMouse ? "#202028" : "transparent"

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData
                    color: root.highlighted === index ? root.foreground : root.hint
                    font.pixelSize: Typography.scaled(15, backend.fontSizePercent, Window.window)
                    elide: Text.ElideRight
                }

                MouseArea {
                    id: suggestionMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: if (!suggestionList.reveal.running && !suggestionList.moving)
                        root.highlighted = index
                    onPositionChanged: if (!suggestionList.reveal.running && !suggestionList.moving)
                        root.highlighted = index
                    // Commit on press: the field losing focus on the press can
                    // hide the panel before a click is delivered.
                    onPressed: root.submit(modelData)
                }
            }
        }
    }
}
