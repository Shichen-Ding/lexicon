import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Typography.js" as Typography

Column {
    id: notes
    required property string word
    required property string definition
    property string partOfSpeech: ""
    property string source: ""
    property var sentences: []
    property var wordsBySentence: null
    property var linkTargets: null
    property string linkSignature: ""
    property var highlightDefinition: null
    property var highlightSentence: null
    signal wordLinkActivated(string word)

    function escapeText(text) {
        return text.replace(/&/g, "&amp;").replace(/</g, "&lt;")
                   .replace(/>/g, "&gt;").replace(/\r?\n/g, "<br>")
    }

    function wordLink(target, label, renderText = escapeText) {
        return '<a href="' + encodeURIComponent(target) + '">' + renderText(label) + '</a>'
    }

    function linkedSentence(sentence) {
        const quoted = qsTr("“%1”").arg(sentence)
        return linkedText(quoted, Array.from(wordsBySentence?.get(sentence) || []), "sentence")
    }

    function linkedDefinition(text) {
        return linkedText(text, [], "definition")
    }

    function linkedText(text, sharedWords, kind) {
        const highlightText = kind === "sentence" ? highlightSentence : highlightDefinition
        const currentWord = word.toLowerCase()
        const key = kind === "sentence" ? JSON.stringify([currentWord, text])
                                        : JSON.stringify([kind, currentWord, text])
        const signature = JSON.stringify(["word-forms-v1", linkSignature, sharedWords])
        const renderText = highlightText || escapeText
        const cached = highlightText ? "" : backend.cachedSentenceLinks(key, signature)
        if (cached)
            return cached

        if (!linkTargets?.size)
            return renderText(text)

        const alternatives = Array.from(linkTargets.keys()).sort((a, b) => b.length - a.length)
        const pattern = alternatives.map(target => target.replace(/[.*+?^${}()|[\]\\]/g, "\\$&"))
        const matches = new RegExp("\\b(?:" + pattern.join("|") + ")\\b", "gi")
        const linkedWords = new Set()
        let result = ""
        let offset = 0
        let match
        while ((match = matches.exec(text)) !== null) {
            result += renderText(text.slice(offset, match.index))
            const target = linkTargets.get(match[0].toLowerCase())
            linkedWords.add(target)
            result += target.toLowerCase() === currentWord ? renderText(match[0]) : wordLink(target, match[0], renderText)
            offset = matches.lastIndex
        }
        result += renderText(text.slice(offset))
        const otherLinks = sharedWords
            .filter(target => target.toLowerCase() !== currentWord && !linkedWords.has(target))
            .map(target => wordLink(target, target))
        if (otherLinks.length)
            result += " (" + otherLinks.join(", ") + ")"
        if (!highlightText)
            backend.cacheSentenceLinks(key, signature, result)
        return result
    }

    required property Component definitionContent
    property bool definitionActionAlwaysVisible: false
    property Component definitionAction
    property Component afterDefinition
    property bool addBesideDefinition: false
    required property QtObject sentenceEditors
    property string additionDraft: ""

    function beginAddingSentence() {
        const previous = sentenceEditors.activeAddition
        if (previous && previous !== notes && previous.originalSentence === "")
            previous.originalSentence = null
        sentenceEditors.activeAddition = notes
        originalSentence = ""
    }

    // null means closed, and an empty string opens the editor for a new sentence.
    property var originalSentence: null
    readonly property bool editing: originalSentence !== null
    spacing: 8

    onWordChanged: {
        originalSentence = null
        additionDraft = ""
    }
    onDefinitionChanged: {
        originalSentence = null
        additionDraft = ""
    }

    Column {
        width: notes.width
        spacing: 4

        RowLayout {
            width: notes.width
            spacing: 6

            HoverHandler {
                id: definitionHover
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            }

            Loader {
                Layout.fillWidth: true
                sourceComponent: notes.definitionContent
            }

            Item {
                visible: notes.addBesideDefinition
                Layout.preferredWidth: definitionAdd.width
                Layout.preferredHeight: definitionAdd.height
                Layout.alignment: Qt.AlignTop

                AddSentenceButton {
                    id: definitionAdd
                    visible: definitionHover.hovered && !notes.editing
                }
            }

            Item {
                visible: notes.definitionAction !== null
                Layout.preferredWidth: 34
                Layout.preferredHeight: 34
                Layout.alignment: Qt.AlignTop

                Loader {
                    anchors.fill: parent
                    visible: notes.definitionActionAlwaysVisible || definitionHover.hovered
                    sourceComponent: notes.definitionAction
                }
            }
        }

        InlineEditor {
            active: notes.addBesideDefinition && notes.originalSentence === ""
        }
    }

    Loader {
        width: notes.width
        sourceComponent: notes.afterDefinition
        visible: height > 0
    }

    Text {
        visible: !notes.addBesideDefinition && notes.sentences.length > 0
        text: qsTr("%1 (%L2)").arg(qsTr("My sentences")).arg(notes.sentences.length)
        color: "#c5b8e0"
        font.pixelSize: Typography.scaled(Typography.sectionLabelSize, backend.fontSizePercent, Window.window)
        font.weight: Font.Medium
    }

    Repeater {
        model: notes.sentences
        delegate: Column {
            id: savedSentence
            required property string modelData
            readonly property bool revising: notes.originalSentence === modelData
            width: notes.width
            spacing: 4

            RowLayout {
                width: parent.width
                visible: !savedSentence.revising
                spacing: 6

                HoverHandler {
                    id: sentenceHover
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                }

                Text {
                    Layout.fillWidth: true
                    id: sentenceText
                    font.family: lexiconTextFamily
                    text: notes.wordsBySentence ? notes.linkedSentence(savedSentence.modelData)
                                                : qsTr("“%1”").arg(savedSentence.modelData)
                    textFormat: notes.wordsBySentence ? Text.StyledText : Text.PlainText
                    linkColor: theme.accent
                    onLinkActivated: (link) => notes.wordLinkActivated(decodeURIComponent(link))

                    WordLinkPreview {
                        link: sentenceText.hoveredLink
                        hoverPosition: wordLinkHover.point.position
                    }
                    HoverHandler {
                        id: wordLinkHover
                        cursorShape: sentenceText.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor
                    }
                    color: "#f4e6c9"
                    font.italic: true
                    font.pixelSize: Typography.scaled(14, backend.fontSizePercent, Window.window)
                    wrapMode: Text.Wrap
                }

                Item {
                    Layout.preferredWidth: sentenceActions.implicitWidth
                    Layout.preferredHeight: sentenceActions.implicitHeight
                    Layout.alignment: Qt.AlignTop
                    visible: !notes.editing

                    Row {
                        id: sentenceActions
                        visible: sentenceHover.hovered

                        ToolButton {
                            ClickCursor {}
                            width: 32
                            height: 32
                            display: AbstractButton.IconOnly
                            icon.source: copied.running ? "qrc:/icons/check.svg" : "qrc:/icons/copy.svg"
                            icon.width: 18
                            icon.height: 18
                            Accessible.name: qsTr("Copy sentence")
                            HoverTip {
                                text: parent.Accessible.name
                                visible: parent.hovered && !copied.running
                            }
                            onClicked: {
                                backend.copySentence(savedSentence.modelData)
                                copied.restart()
                            }

                            Timer {
                                id: copied
                                interval: 1500
                            }
                        }

                        ToolButton {
                            ClickCursor {}
                            width: 32
                            height: 32
                            display: AbstractButton.IconOnly
                            icon.source: "qrc:/icons/edit.svg"
                            icon.width: 18
                            icon.height: 18
                            Accessible.name: qsTr("Edit sentence")
                            HoverTip {
                                text: parent.Accessible.name
                                visible: parent.hovered
                            }
                            onClicked: {
                                deleteFailure.visible = false
                                notes.originalSentence = savedSentence.modelData
                            }
                        }

                        ToolButton {
                            ClickCursor {}
                            width: 32
                            height: 32
                            display: AbstractButton.IconOnly
                            icon.source: "qrc:/icons/trash.svg"
                            icon.width: 18
                            icon.height: 18
                            icon.color: "#ff777e"
                            Accessible.name: qsTr("Delete sentence")
                            HoverTip {
                                text: parent.Accessible.name
                                visible: parent.hovered
                            }
                            onClicked: {
                                if (!backend.deleteSentence(notes.word, notes.partOfSpeech,
                                                            notes.definition, savedSentence.modelData))
                                    deleteFailure.visible = true
                            }
                        }
                    }
                }
            }

            Label {
                id: deleteFailure
                width: parent.width
                visible: false
                text: qsTr("Could not delete the sentence. Try again.")
                wrapMode: Text.Wrap
            }

            InlineEditor {
                active: savedSentence.revising
            }
        }
    }

    AddSentenceButton {
        anchors.horizontalCenter: parent.horizontalCenter
        visible: !notes.addBesideDefinition && !notes.editing
    }

    InlineEditor {
        active: !notes.addBesideDefinition && notes.originalSentence === ""
    }

    component AddSentenceButton: Button {
        ClickCursor {}
        id: addSentenceButton
        width: 36
        height: 34
        leftPadding: 0
        rightPadding: 0
        topPadding: 0
        bottomPadding: 0
        text: "+"
        Accessible.name: qsTr("Add sentence")
        HoverTip {
            text: parent.Accessible.name
            visible: parent.hovered
        }
        contentItem: Item {
            Rectangle {
                anchors.centerIn: parent
                width: 14
                height: 2
                radius: 1
                color: "#e9e9ec"
            }

            Rectangle {
                anchors.centerIn: parent
                width: 2
                height: 14
                radius: 1
                color: "#e9e9ec"
            }
        }
        opacity: hovered || visualFocus ? 1 : 0.72
        background: Rectangle {
            color: "transparent"
            border.color: addSentenceButton.visualFocus ? theme.accent : "transparent"
            radius: Math.min(6, theme.radius)
        }
        onClicked: notes.beginAddingSentence()
    }

    component InlineEditor: Loader {
        width: notes.width
        visible: active
        height: item ? item.implicitHeight : 0
        sourceComponent: sentenceEditor
    }

    Component {
        id: sentenceEditor

        Column {
            id: editor
            spacing: original.length ? 4 : 8
            readonly property string original: notes.originalSentence ?? ""

            TextArea {
                id: sentence
                font.family: lexiconTextFamily
                width: notes.width
                placeholderText: qsTr("Paste or type a source sentence")
                Accessible.name: editor.original.length ? qsTr("Edit sentence") : placeholderText
                wrapMode: TextEdit.Wrap
                font.pixelSize: Typography.scaled(14, backend.fontSizePercent, Window.window)
                topPadding: editor.original.length ? 6 : 12
                bottomPadding: topPadding
                implicitHeight: Math.max(editor.original.length ? 0 : 72,
                                         contentHeight + topPadding + bottomPadding)

                onTextChanged: {
                    if (!editor.original && notes.originalSentence === "")
                        notes.additionDraft = text
                }

                Component.onCompleted: {
                    text = editor.original || notes.additionDraft
                    cursorPosition = length
                    forceActiveFocus()
                }
            }

            Row {
                spacing: 8

                Button {
                    ClickCursor {}
                    text: qsTr("Save sentence")
                    enabled: sentence.text.trim().length > 0
                    onClicked: {
                        const original = notes.originalSentence
                        const saved = original
                            ? backend.reviseSentence(notes.word, notes.partOfSpeech, notes.definition,
                                                     original, sentence.text)
                            : backend.saveSentence(notes.word, notes.partOfSpeech, notes.definition,
                                                   sentence.text, notes.source)
                        if (saved) {
                            if (!original)
                                notes.additionDraft = ""
                            notes.originalSentence = null
                        } else
                            failure.visible = true
                    }
                }

                Button {
                    ClickCursor {}
                    text: qsTr("Cancel")
                    flat: true
                    onClicked: {
                        if (!editor.original)
                            notes.additionDraft = ""
                        notes.originalSentence = null
                    }
                }
            }

            Label {
                id: failure
                width: parent.width
                visible: false
                text: qsTr("Could not save the sentence. Your text is still above.")
                wrapMode: Text.Wrap
            }
        }
    }
}
