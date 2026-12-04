import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import "Typography.js" as Typography

// The definition card: the word, its pronunciation, then one block per part
// of speech with numbered senses, examples, and clickable synonyms.
Column {
    id: root
    required property ModelSettings modelSettings
    required property QtObject sentenceEditors
    property int nextRefinementId: 0
    property string word: ""
    property var entries: []
    property color foreground: "#e9e9ec"
    property color hint: "#9898a2"
    property color surface: "#17171b"
    property color line: "#2a2a33"
    property color accent: theme.accent

    property var linkTargets: null
    property string linkSignature: ""
    signal lookupRequested(string word)
    signal wordLinkActivated(string word)

    property string contextMeaning: ""
    property string contextSentence: ""
    property bool showAllDefinitions: false
    readonly property int definitionCount: entries.reduce((count, entry) => count + entry.senses.length, 0)
    readonly property bool canFocusDefinition: contextMeaning.length > 0 && definitionCount > 1
    readonly property var bestEntry: canFocusDefinition ? closestContextEntry() : null
    readonly property var displayedEntries: bestEntry && !showAllDefinitions ? [bestEntry] : entries

    onWordChanged: showAllDefinitions = false
    onContextMeaningChanged: showAllDefinitions = false

    function keywords(text) {
        const stopWords = new Set(["about", "after", "also", "another", "been", "being", "from",
            "have", "into", "more", "only", "some", "someone", "something", "than", "that",
            "their", "them", "then", "there", "these", "they", "this", "those", "used", "very",
            "what", "when", "where", "which", "while", "will", "with", "would", "your"])
        const words = text.toLowerCase().match(/[a-z]{4,}/g) || []
        return new Set(words.filter(word => !stopWords.has(word))
            .map(word => word.length > 4 ? word.replace(/(ing|ed|s)$/, "") : word))
    }

    function closestContextEntry() {
        const glossWords = keywords(contextMeaning)
        const sentenceWords = keywords(contextSentence)
        for (const term of keywords(word)) {
            glossWords.delete(term)
            sentenceWords.delete(term)
        }
        let best = null
        let bestScore = -1
        for (const entry of entries) {
            for (const sense of entry.senses) {
                const definitionWords = keywords(sense.definition)
                const exampleWords = keywords((sense.examples || []).join(" "))
                let score = 0
                for (const term of glossWords)
                    score += definitionWords.has(term) ? 4 : exampleWords.has(term) ? 2 : 0
                for (const term of sentenceWords) {
                    if (!glossWords.has(term))
                        score += definitionWords.has(term) || exampleWords.has(term) ? 1 : 0
                }
                if (score > bestScore) {
                    bestScore = score
                    best = Object.assign({}, entry, { senses: [sense] })
                }
            }
        }
        return best
    }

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

    property bool compact: false

    spacing: compact ? 18 : 30

    Column {
        width: parent.width
        spacing: 8

        Text {
            width: parent.width
            text: root.word
            color: root.foreground
            font.pixelSize: Typography.scaled(root.compact ? 28 : 35, backend.fontSizePercent, Window.window)
            font.weight: Font.DemiBold
            font.letterSpacing: -0.4
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }

        FrequencyBadge {
            word: root.visible ? root.word : ""
        }

        Text {
            width: parent.width
            visible: text.length > 0
            text: root.pronunciations.slice(0, 3).join("   ·   ")
            color: root.hint
            font.pixelSize: Typography.scaled(15, backend.fontSizePercent, Window.window)
            wrapMode: Text.Wrap
        }

        Text {
            width: parent.width
            visible: text.length > 0
            text: root.formsText
            color: root.hint
            font.pixelSize: Typography.scaled(13, backend.fontSizePercent, Window.window)
            wrapMode: Text.Wrap
        }
    }

    Row {
        width: parent.width
        spacing: 8
        visible: root.canFocusDefinition

        Button {
            ClickCursor {}
            flat: true
            text: root.showAllDefinitions ? qsTr("Show closest definition") : qsTr("Show all definitions")
            onClicked: root.showAllDefinitions = !root.showAllDefinitions
        }
    }

    Repeater {
        model: root.displayedEntries

        delegate: Column {
            id: part
            readonly property string partOfSpeech: modelData.partOfSpeech || ""
            width: parent.width
            spacing: 12

            Text {
                width: parent.width
                text: (modelData.partOfSpeech || "").toUpperCase()
                visible: text.length > 0
                color: root.accent
                font.pixelSize: Typography.scaled(12, backend.fontSizePercent, Window.window)
                font.weight: Font.Medium
                font.letterSpacing: 1.4
            }

            Repeater {
                model: modelData.senses

                delegate: Row {
                    width: parent.width
                    spacing: definitionNumber.visible ? 12 : 0

                    Text {
                        id: definitionNumber
                        visible: !root.canFocusDefinition || root.showAllDefinitions
                        width: 24
                        text: (index + 1) + "."
                        color: root.hint
                        font.pixelSize: Typography.scaled(15, backend.fontSizePercent, Window.window)
                        horizontalAlignment: Text.AlignRight
                    }

                    SentenceNotes {
                        id: dictionarySenseNotes
                        sentenceEditors: root.sentenceEditors
                        property int refinementId: 0
                        property string refinementError: ""
                        readonly property string displayedDefinition: savedSense?.originalDefinition ? savedSense.definition : definition
                            .replace(/\s+(?:\\r\\n|[\\/]n)\s+|\s*[\r\n]+\s*/g, " ")
                            .replace(/(\bpast )particle(?= of\b)/gi, "$1participle")

                        linkTargets: root.linkTargets
                        linkSignature: root.linkSignature
                        width: parent.width - (definitionNumber.visible ? 36 : 0)
                        word: root.word
                        addBesideDefinition: true
                        source: backend.source
                        definition: modelData.definition
                        partOfSpeech: part.partOfSpeech
                        readonly property var savedSense: backend.dictionarySenses.find(sense =>
                            (sense.originalDefinition ?? sense.definition) === definition.trim()
                            && sense.partOfSpeech === partOfSpeech)
                        sentences: savedSense?.sentences ?? []

                        definitionActionAlwaysVisible: !!savedSense?.originalDefinition
                        definitionAction: ToolButton {
                            flat: true
                            padding: 6
                            icon.source: dictionarySenseNotes.definitionActionAlwaysVisible
                                ? "qrc:/icons/undo.svg" : "qrc:/icons/wand.svg"
                            icon.width: 20
                            icon.height: 20
                            icon.color: hovered ? root.foreground : root.hint
                            Accessible.name: dictionarySenseNotes.definitionActionAlwaysVisible
                                ? qsTr("Restore original definition") : qsTr("Clarify this definition")
                            enabled: dictionarySenseNotes.definitionActionAlwaysVisible || !root.modelSettings.busy
                            ClickCursor {}
                            HoverTip {
                                text: parent.Accessible.name
                                visible: parent.hovered
                            }

                            onClicked: {
                                if (dictionarySenseNotes.definitionActionAlwaysVisible) {
                                    dictionarySenseNotes.refinementError = backend.restoreDefinition(
                                        dictionarySenseNotes.word, dictionarySenseNotes.partOfSpeech,
                                        dictionarySenseNotes.savedSense.originalDefinition)
                                        ? "" : qsTr("Could not restore the original definition. Try again.")
                                    return
                                }
                                const settings = root.modelSettings
                                if (!settings.modelReady())
                                    return
                                dictionarySenseNotes.refinementError = ""
                                dictionarySenseNotes.refinementId = ++root.nextRefinementId
                                backend.refineDefinition(dictionarySenseNotes.refinementId,
                                    dictionarySenseNotes.word, dictionarySenseNotes.partOfSpeech,
                                    dictionarySenseNotes.definition, dictionarySenseNotes.displayedDefinition,
                                    dictionarySenseNotes.source, settings.provider.endpoint,
                                    settings.provider.model, settings.apiKey)
                            }
                        }

                        Connections {
                            target: backend
                            function onDefinitionRefined(id, error) {
                                if (id !== dictionarySenseNotes.refinementId)
                                    return
                                dictionarySenseNotes.refinementId = 0
                                dictionarySenseNotes.refinementError = error
                            }
                        }

                        definitionContent: Column {
                            spacing: 4

                            SelectableDefinition {
                                width: parent.width
                                markup: dictionarySenseNotes.linkedDefinition(dictionarySenseNotes.displayedDefinition)
                                linkColor: root.accent
                                onLinkActivated: (link) => root.wordLinkActivated(decodeURIComponent(link))
                                color: root.foreground
                                font.pixelSize: Typography.scaled(16, backend.fontSizePercent, Window.window)
                                lineSpacingPercent: 140
                            }

                            Text {
                                width: parent.width
                                visible: text.length > 0
                                text: dictionarySenseNotes.refinementId ? qsTr("Refining definition…")
                                    : dictionarySenseNotes.refinementError
                                color: dictionarySenseNotes.refinementError ? "#ff9ba0" : root.hint
                                font.pixelSize: Typography.scaled(14, backend.fontSizePercent, Window.window)
                                textFormat: Text.PlainText
                                wrapMode: Text.Wrap
                            }
                        }

                        afterDefinition: Text {
                            height: text.length > 0 ? implicitHeight : 0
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
                            font.pixelSize: Typography.scaled(14, backend.fontSizePercent, Window.window)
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
                    font.pixelSize: Typography.scaled(12, backend.fontSizePercent, Window.window)
                    font.letterSpacing: 1
                }

                Flow {
                    width: parent.width
                    spacing: 6

                    Repeater {
                        model: modelData.synonyms.slice(0, 10)

                        delegate: Rectangle {
                            width: Math.min(parent.width, synonymText.implicitWidth + 20)
                            height: 26
                            radius: Math.min(4, theme.radius)
                            color: synonymMouse.containsMouse
                                   ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.22)
                                   : "#1c1c22"

                            Text {
                                id: synonymText
                                width: parent.width - 20
                                anchors.centerIn: parent
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                                text: modelData
                                color: root.foreground
                                font.pixelSize: Typography.scaled(13, backend.fontSizePercent, Window.window)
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
                        font.pixelSize: Typography.scaled(12, backend.fontSizePercent, Window.window)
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
                    font.pixelSize: Typography.scaled(12, backend.fontSizePercent, Window.window)
                    font.letterSpacing: 1
                }

                Flow {
                    width: parent.width
                    spacing: 6

                    Repeater {
                        model: modelData.antonyms.slice(0, 8)

                        delegate: Rectangle {
                            width: Math.min(parent.width, antonymText.implicitWidth + 20)
                            height: 26
                            radius: Math.min(4, theme.radius)
                            color: antonymMouse.containsMouse
                                   ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.22)
                                   : "#1c1c22"

                            Text {
                                id: antonymText
                                width: parent.width - 20
                                anchors.centerIn: parent
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                                text: modelData
                                color: root.foreground
                                font.pixelSize: Typography.scaled(13, backend.fontSizePercent, Window.window)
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
                        font.pixelSize: Typography.scaled(12, backend.fontSizePercent, Window.window)
                    }
                }
            }
        }
    }
}
