import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material

// The definition card: the word, its pronunciation, then one block per part
// of speech with numbered senses, examples, and clickable synonyms.
Column {
    id: root
    property string word: ""
    property var entries: []
    property color foreground: "#e9e9ec"
    property color hint: "#9898a2"
    property color surface: "#17171b"
    property color line: "#2a2a33"
    property color accent: theme.accent

    signal lookupRequested(string word)

    readonly property var pronunciations: {
        const out = []
        for (let i = 0; i < root.entries.length; ++i) {
            const list = root.entries[i].pronunciations || []
            for (let j = 0; j < list.length; ++j)
                if (out.indexOf(list[j]) < 0)
                    out.push(list[j])
        }
        return out
    }

    readonly property var forms: {
        const out = []
        for (let i = 0; i < root.entries.length; ++i) {
            const list = root.entries[i].forms || []
            for (let j = 0; j < list.length; ++j) {
                const form = list[j]
                if (out.indexOf(form) < 0 && form.toLowerCase() !== root.word.toLowerCase())
                    out.push(form)
            }
        }
        return out
    }

    readonly property string formsText: {
        if (forms.length === 0)
            return ""
        const shown = forms.slice(0, 5).join(", ")
        return qsTr("Forms") + ": " + shown + (forms.length > 5 ? " …" : "")
    }

    spacing: 30

    Column {
        width: parent.width
        spacing: 8

        Text {
            width: parent.width
            text: root.word
            color: root.foreground
            font.pixelSize: 42
            font.weight: Font.DemiBold
            font.letterSpacing: -0.4
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }

        Text {
            width: parent.width
            visible: text.length > 0
            text: root.pronunciations.slice(0, 3).join("   ·   ")
            color: root.hint
            font.pixelSize: 15
            wrapMode: Text.Wrap
        }

        Text {
            width: parent.width
            visible: text.length > 0
            text: root.formsText
            color: root.hint
            font.pixelSize: 13
            wrapMode: Text.Wrap
        }
    }

    Repeater {
        model: root.entries

        delegate: Column {
            width: parent.width
            spacing: 12

            Text {
                width: parent.width
                text: (modelData.partOfSpeech || "").toUpperCase()
                visible: text.length > 0
                color: root.accent
                font.pixelSize: 12
                font.weight: Font.Medium
                font.letterSpacing: 1.4
            }

            Repeater {
                model: modelData.senses

                delegate: Row {
                    width: parent.width
                    spacing: 12

                    Text {
                        width: 24
                        text: (index + 1) + "."
                        color: root.hint
                        font.pixelSize: 15
                        horizontalAlignment: Text.AlignRight
                    }

                    Column {
                        width: parent.width - 36
                        spacing: 8

                        Text {
                            width: parent.width
                            text: modelData.definition
                            color: root.foreground
                            font.pixelSize: 16
                            lineHeight: 1.4
                            lineHeightMode: Text.ProportionalHeight
                            wrapMode: Text.WordWrap
                        }

                        Text {
                            width: parent.width
                            visible: text.length > 0
                            text: {
                                const examples = modelData.examples || []
                                const shown = []
                                for (let i = 0; i < Math.min(examples.length, 2); ++i) {
                                    let example = examples[i]
                                    if (example.length > 200) {
                                        // Cut at a word, not in the middle of
                                        // one, and keep the open quote short.
                                        const cut = example.lastIndexOf(" ", 197)
                                        example = example.slice(0, cut > 0 ? cut : 197).trim() + "…"
                                    }
                                    shown.push("“" + example + "”")
                                }
                                return shown.join("  ")
                            }
                            color: root.hint
                            font.pixelSize: 14
                            font.italic: true
                            lineHeight: 1.4
                            lineHeightMode: Text.ProportionalHeight
                            wrapMode: Text.WordWrap
                        }
                    }
                }
            }

            Column {
                width: parent.width
                spacing: 8
                visible: modelData.synonyms && modelData.synonyms.length > 0

                Text {
                    text: qsTr("Synonyms")
                    color: root.hint
                    font.pixelSize: 12
                    font.letterSpacing: 1
                }

                Flow {
                    width: parent.width
                    spacing: 6

                    Repeater {
                        model: modelData.synonyms.slice(0, 10)

                        delegate: Rectangle {
                            width: synonymText.implicitWidth + 20
                            height: 26
                            radius: Math.min(4, theme.radius)
                            color: synonymMouse.containsMouse
                                   ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.22)
                                   : "#1c1c22"

                            Text {
                                id: synonymText
                                anchors.centerIn: parent
                                text: modelData
                                color: root.foreground
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: synonymMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.lookupRequested(modelData)
                            }
                        }
                    }

                    Text {
                        height: 26
                        verticalAlignment: Text.AlignVCenter
                        visible: modelData.synonyms.length > 10
                        text: "+" + (modelData.synonyms.length - 10)
                        color: root.hint
                        font.pixelSize: 12
                    }
                }
            }

            Column {
                width: parent.width
                spacing: 8
                visible: modelData.antonyms && modelData.antonyms.length > 0

                Text {
                    text: qsTr("Antonyms")
                    color: root.hint
                    font.pixelSize: 12
                    font.letterSpacing: 1
                }

                Flow {
                    width: parent.width
                    spacing: 6

                    Repeater {
                        model: modelData.antonyms.slice(0, 8)

                        delegate: Rectangle {
                            width: antonymText.implicitWidth + 20
                            height: 26
                            radius: Math.min(4, theme.radius)
                            color: antonymMouse.containsMouse
                                   ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.22)
                                   : "#1c1c22"

                            Text {
                                id: antonymText
                                anchors.centerIn: parent
                                text: modelData
                                color: root.foreground
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: antonymMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.lookupRequested(modelData)
                            }
                        }
                    }

                    Text {
                        height: 26
                        verticalAlignment: Text.AlignVCenter
                        visible: modelData.antonyms.length > 8
                        text: "+" + (modelData.antonyms.length - 8)
                        color: root.hint
                        font.pixelSize: 12
                    }
                }
            }
        }
    }
}
