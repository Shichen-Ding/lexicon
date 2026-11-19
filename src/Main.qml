import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

ApplicationWindow {
    id: win
    width: 820
    height: 680
    minimumWidth: 560
    minimumHeight: 460
    visible: true
    title: "Lexicon"
    color: "#0e0e10"

    Material.theme: Material.Dark
    Material.accent: win.accentColor
    Material.background: "#17171b"
    Material.foreground: "#e9e9ec"
    Material.roundedScale: theme.radius

    property bool helpVisible: false
    property color accentColor: theme.accent
    property color textPrimary: "#e9e9ec"
    property color textSecondary: "#9898a2"
    property color surfaceColor: "#17171b"
    property color lineColor: "#2a2a33"
    readonly property bool typing: search.field.activeFocus
    readonly property int textAlign: Qt.application.layoutDirection === Qt.RightToLeft ? Text.AlignRight : Text.AlignLeft

    function lookup(word) {
        word = (word || "").trim()
        if (word.length === 0)
            return
        search.setText(word)
        backend.search(word)
    }

    function chooseSource(index) {
        const list = backend.sources
        if (index >= 0 && index < list.length)
            backend.source = list[index].id
    }

    Shortcut { sequences: [StandardKey.Quit]; context: Qt.ApplicationShortcut; onActivated: Qt.quit() }
    Shortcut {
        sequence: "Q"; context: Qt.ApplicationShortcut
        enabled: !win.typing && !win.helpVisible
        onActivated: Qt.quit()
    }
    Shortcut {
        sequence: "?"; context: Qt.ApplicationShortcut
        enabled: !win.typing
        onActivated: win.helpVisible = !win.helpVisible
    }
    Shortcut {
        sequence: "Esc"; context: Qt.ApplicationShortcut
        enabled: win.helpVisible
        onActivated: win.helpVisible = false
    }
    Shortcut {
        sequence: "Ctrl+L"; context: Qt.ApplicationShortcut
        onActivated: search.focusField()
    }
    Shortcut {
        sequence: "/"; context: Qt.ApplicationShortcut
        enabled: !win.typing && !win.helpVisible
        onActivated: search.focusField()
    }
    Shortcut {
        sequence: "R"; context: Qt.ApplicationShortcut
        enabled: !win.typing && !win.helpVisible && backend.status === "error"
        onActivated: backend.retry()
    }
    Shortcut {
        sequence: "Ctrl+1"; context: Qt.ApplicationShortcut
        onActivated: win.chooseSource(0)
    }
    Shortcut {
        sequence: "Ctrl+2"; context: Qt.ApplicationShortcut
        onActivated: win.chooseSource(1)
    }
    Shortcut {
        sequence: "Ctrl+3"; context: Qt.ApplicationShortcut
        onActivated: win.chooseSource(2)
    }

    onHelpVisibleChanged: backend.clearSuggestions()

    Item {
        anchors.fill: parent
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            Item {
                Layout.fillWidth: true
                Layout.topMargin: 24
                Layout.bottomMargin: 4
                implicitHeight: header.implicitHeight
                // The suggestion list hangs below the search bar and must paint
                // over the results, which are a sibling of this header.
                z: 5

                Column {
                    id: header
                    width: Math.min(parent.width - 56, 720)
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 16

                    Item {
                        width: parent.width
                        height: 26

                        Text {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: "LEXICON"
                            color: win.textSecondary
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            font.letterSpacing: 2.6
                        }

                        Rectangle {
                            id: helpButton
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: 26
                            height: 26
                            radius: Math.min(4, theme.radius)
                            color: helpMouse.containsMouse ? "#202028" : "transparent"
                            border.width: 1
                            border.color: win.lineColor

                            Text {
                                anchors.centerIn: parent
                                text: "?"
                                color: win.textSecondary
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: helpMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.helpVisible = !win.helpVisible
                            }
                        }
                    }

                    SearchBar {
                        id: search
                        width: parent.width
                        z: 10
                        foreground: win.textPrimary
                        hint: win.textSecondary
                        surface: win.surfaceColor
                        line: win.lineColor
                        onSearchRequested: (word) => win.lookup(word)
                    }

                    SourceBar {
                        width: parent.width
                        hint: win.textSecondary
                        line: win.lineColor
                    }
                }
            }

            ScrollView {
                id: scroll
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.topMargin: 20
                clip: true
                contentWidth: availableWidth
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                ScrollBar.vertical.policy: ScrollBar.AsNeeded

                Item {
                    id: page
                    width: scroll.availableWidth
                    height: contentColumn.height + 64

                    Column {
                        id: contentColumn
                        width: Math.min(720, page.width - 56)
                        x: (page.width - width) / 2
                        y: 8
                        spacing: 24

                        // Before the first search: one sentence and what was
                        // looked up before.
                        Column {
                            width: parent.width
                            spacing: 18
                            visible: backend.status === "idle"

                            Text {
                                width: parent.width
                                text: qsTr("Type a word and press Enter.")
                                color: win.textSecondary
                                font.pixelSize: 16
                                wrapMode: Text.Wrap
                                horizontalAlignment: win.textAlign
                            }

                            Column {
                                width: parent.width
                                spacing: 10
                                visible: backend.history.length > 0

                                Item {
                                    width: parent.width
                                    height: 20

                                    Text {
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: qsTr("Recent")
                                        color: win.textPrimary
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                        font.letterSpacing: 1.2
                                    }

                                    Text {
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: qsTr("Clear")
                                        color: clearMouse.containsMouse ? win.textPrimary : win.textSecondary
                                        font.pixelSize: 12

                                        MouseArea {
                                            id: clearMouse
                                            anchors.fill: parent
                                            anchors.margins: -4
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: backend.clearHistory()
                                        }
                                    }
                                }

                                Flow {
                                    width: parent.width
                                    spacing: 8

                                    Repeater {
                                        model: backend.history

                                        delegate: Rectangle {
                                            width: wordText.implicitWidth + 24
                                            height: 30
                                            radius: Math.min(6, theme.radius)
                                            color: wordMouse.containsMouse ? "#202028" : win.surfaceColor
                                            border.width: 1
                                            border.color: win.lineColor

                                            Text {
                                                id: wordText
                                                anchors.centerIn: parent
                                                text: modelData
                                                color: win.textSecondary
                                                font.pixelSize: 13
                                            }

                                            MouseArea {
                                                id: wordMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: win.lookup(modelData)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Row {
                            width: parent.width
                            spacing: 12
                            visible: backend.status === "loading"

                            BusyIndicator {
                                width: 22
                                height: 22
                                running: backend.status === "loading"
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: qsTr("Searching…")
                                color: win.textSecondary
                                font.pixelSize: 15
                            }
                        }

                        Column {
                            width: parent.width
                            spacing: 12
                            visible: backend.status === "missing"

                            Text {
                                width: parent.width
                                text: qsTr("No definitions found for “%1”.").arg(backend.word)
                                color: win.textPrimary
                                font.pixelSize: 22
                                font.weight: Font.Medium
                                wrapMode: Text.Wrap
                                horizontalAlignment: win.textAlign
                            }

                            Text {
                                width: parent.width
                                text: qsTr("Check the spelling, or try another source.")
                                color: win.textSecondary
                                font.pixelSize: 15
                                wrapMode: Text.Wrap
                                horizontalAlignment: win.textAlign
                            }
                        }

                        Rectangle {
                            width: parent.width
                            implicitHeight: errorColumn.implicitHeight + 40
                            visible: backend.status === "error"
                            radius: Math.min(10, theme.radius)
                            color: win.surfaceColor
                            border.width: 1
                            border.color: win.lineColor

                            Column {
                                id: errorColumn
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.margins: 20
                                spacing: 16

                                Text {
                                    width: parent.width
                                    text: backend.error
                                    color: win.textPrimary
                                    font.pixelSize: 15
                                    wrapMode: Text.Wrap
                                    horizontalAlignment: win.textAlign
                                }

                                Rectangle {
                                    width: retryLabel.implicitWidth + 28
                                    height: 34
                                    radius: Math.min(6, theme.radius)
                                    color: retryMouse.containsMouse ? Qt.lighter(win.accentColor, 1.12) : win.accentColor

                                    Text {
                                        id: retryLabel
                                        anchors.centerIn: parent
                                        text: qsTr("Try again")
                                        color: theme.accentForeground
                                        font.pixelSize: 13
                                        font.weight: Font.Medium
                                    }

                                    MouseArea {
                                        id: retryMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: backend.retry()
                                    }
                                }
                            }
                        }

                        Column {
                            width: parent.width
                            spacing: 30
                            visible: backend.status === "found"

                            ResultView {
                                width: parent.width
                                word: backend.word
                                entries: backend.entries
                                foreground: win.textPrimary
                                hint: win.textSecondary
                                surface: win.surfaceColor
                                line: win.lineColor
                                onLookupRequested: (word) => win.lookup(word)
                            }

                            Text {
                                width: parent.width
                                text: qsTr("Definitions from %1").arg(backend.sourceName)
                                color: sourceMouse.containsMouse ? win.accentColor : win.textSecondary
                                font.pixelSize: 13
                                font.underline: sourceMouse.containsMouse
                                wrapMode: Text.Wrap
                                horizontalAlignment: win.textAlign

                                MouseArea {
                                    id: sourceMouse
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Qt.openUrlExternally(backend.sourcePage)
                                }
                            }
                        }
                    }
                }
            }
        }

        HelpOverlay {
            id: help
            anchors.fill: parent
            z: 50
            visible: win.helpVisible
            foreground: win.textPrimary
            hint: win.textSecondary
            surface: win.surfaceColor
            line: win.lineColor
        }
    }

    Component.onCompleted: search.focusField()
}
