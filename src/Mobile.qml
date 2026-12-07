import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Dialogs
import QtQuick.Layouts

ApplicationWindow {
    id: mobile
    visible: true
    width: 400
    height: 760
    title: qsTr("Lexicon")
    color: "#141419"
    Material.theme: Material.Dark
    Material.accent: theme.accent

    property string importStatus: ""
    readonly property var wordbook: backend.notebook.filter(record =>
        record.word.toLocaleLowerCase().includes(wordFilter.text.trim().toLocaleLowerCase()))

    function dismissToolbarFocus(position) {}

    function lookup(word) {
        const term = word.trim()
        if (!term)
            return
        searchField.text = term
        navigation.currentIndex = 0
        searchField.focus = false
        Qt.inputMethod.hide()
        backend.search(term)
    }

    Shortcut {
        sequence: "Back"
        enabled: navigation.currentIndex !== 0
        onActivated: navigation.currentIndex = 0
    }

    FileDialog {
        id: importFile
        title: qsTr("Import Wordbook")
        nameFilters: [qsTr("Wordbook JSON (*.json)"), qsTr("All files (*)")]
        onAccepted: mobile.importStatus = backend.importNotebook(selectedFile)
            ? qsTr("Wordbook imported.") : qsTr("Could not import this Wordbook file.")
    }

    footer: TabBar {
        id: navigation
        Repeater {
            model: [
                { label: qsTr("Dictionary"), icon: "dictionary" },
                { label: qsTr("Wordbook"), icon: "wordbook" },
                { label: qsTr("Calendar"), icon: "calendar" }
            ]
            TabButton {
                required property var modelData
                text: modelData.label
                Accessible.name: text
                icon.source: "qrc:/icons/" + modelData.icon + ".svg"
                icon.width: 21
                icon.height: 21
                display: AbstractButton.TextUnderIcon
            }
        }
    }

    StackLayout {
        anchors.fill: parent
        anchors.margins: 16
        currentIndex: navigation.currentIndex

        ColumnLayout {
            spacing: 10

            PageHeading {
                page: "dictionary"
                title: qsTr("Dictionary")
                Layout.fillWidth: true
            }

            RowLayout {
                TextField {
                    id: searchField
                    Layout.fillWidth: true
                    placeholderText: qsTr("Look up a word or phrase")
                    Accessible.name: placeholderText
                    inputMethodHints: Qt.ImhNoAutoUppercase
                    EnterKey.type: Qt.EnterKeySearch
                    onAccepted: mobile.lookup(text)
                }

                ToolButton {
                    icon.source: "qrc:/icons/search.svg"
                    display: AbstractButton.IconOnly
                    Accessible.name: qsTr("Search")
                    enabled: searchField.text.trim().length > 0
                    onClicked: mobile.lookup(searchField.text)
                }
            }

            ComboBox {
                Layout.fillWidth: true
                visible: backend.word.length > 0
                model: backend.enabledSources
                textRole: "name"
                valueRole: "id"
                currentIndex: indexOfValue(backend.source)
                Accessible.name: qsTr("Dictionary source")
                onActivated: backend.source = currentValue
            }

            ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: availableWidth
                clip: true

                Column {
                    width: parent.width
                    spacing: 14

                    BusyIndicator {
                        visible: backend.status === "loading"
                        running: visible
                    }

                    Label {
                        width: parent.width
                        visible: backend.status === "missing" || backend.status === "error"
                        text: backend.status === "error" ? backend.error
                            : qsTr("No definitions found for “%1”.").arg(backend.word)
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                    }

                    Label {
                        visible: backend.status === "idle" && backend.history.length
                        text: qsTr("Recent")
                        font.bold: true
                    }

                    Flow {
                        width: parent.width
                        visible: backend.status === "idle"
                        spacing: 6
                        Repeater {
                            model: parent.visible ? backend.history : []
                            Button {
                                required property string modelData
                                text: modelData
                                onClicked: mobile.lookup(modelData)
                            }
                        }
                    }

                    Label {
                        visible: backend.status === "found"
                        width: parent.width
                        text: backend.word
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        font.pixelSize: 27
                        font.bold: true
                    }

                    Repeater {
                        model: backend.status === "found" ? backend.entries : []
                        Column {
                            required property var modelData
                            width: parent.width
                            spacing: 8

                            Label {
                                width: parent.width
                                text: modelData.partOfSpeech || ""
                                color: theme.accent
                                font.bold: true
                                textFormat: Text.PlainText
                            }

                            Label {
                                width: parent.width
                                visible: text.length > 0
                                text: (modelData.pronunciations || []).join(" · ")
                                wrapMode: Text.Wrap
                                textFormat: Text.PlainText
                            }

                            Repeater {
                                model: modelData.senses
                                Column {
                                    required property var modelData
                                    width: parent.width
                                    spacing: 4

                                    Label {
                                        width: parent.width
                                        text: modelData.definition
                                        wrapMode: Text.Wrap
                                        textFormat: Text.PlainText
                                    }

                                    Label {
                                        width: parent.width
                                        visible: text.length > 0
                                        text: (modelData.examples || []).slice(0, 2).join("\n")
                                        wrapMode: Text.Wrap
                                        textFormat: Text.PlainText
                                        opacity: 0.7
                                        font.italic: true
                                    }
                                }
                            }
                        }
                    }

                    Label {
                        width: parent.width
                        visible: backend.status !== "loading" && !!backend.savedContextDefinition
                        text: backend.savedContextDefinition
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        color: theme.accent
                    }
                }
            }
        }

        ColumnLayout {
            spacing: 10
            PageHeading {
                page: "wordbook"
                title: qsTr("Wordbook")
                Layout.fillWidth: true
            }
            RowLayout {
                TextField {
                    id: wordFilter
                    Layout.fillWidth: true
                    placeholderText: qsTr("Filter words")
                    Accessible.name: placeholderText
                }
                Button {
                    text: qsTr("Import")
                    Accessible.name: qsTr("Import Wordbook")
                    onClicked: importFile.open()
                }
            }
            Label {
                Layout.fillWidth: true
                visible: text.length > 0
                text: mobile.importStatus
                wrapMode: Text.Wrap
            }
            Label {
                Layout.fillWidth: true
                visible: mobile.wordbook.length === 0
                text: backend.notebook.length ? qsTr("No matching words.")
                    : qsTr("Import a Wordbook JSON export from Lexicon to see your saved words.")
                wrapMode: Text.Wrap
            }
            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                model: mobile.wordbook
                ScrollBar.vertical: ScrollBar {}
                delegate: ItemDelegate {
                    required property var modelData
                    width: ListView.view.width
                    text: modelData.word
                    onClicked: mobile.lookup(modelData.word)
                }
            }
        }

        ScrollView {
            contentWidth: availableWidth
            clip: true
            ActivityCalendar {
                width: parent.width
            }
        }
    }
}
