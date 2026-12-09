import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Column {
    id: map
    spacing: 12

    required property var entries
    signal wordRequested(string word)

    property string selectedFamily: ""
    property bool creating: false
    property string initialWord: ""
    property string status: ""

    readonly property var families: {
        const names = new Map()
        for (const entry of entries) {
            for (const name of entry.families || [])
                names.set(familyKey(name), name)
        }
        return Array.from(names.values()).sort((a, b) => a.localeCompare(b))
    }
    readonly property string activeFamily: families.find(name => familyKey(name) === familyKey(selectedFamily))
        || families[0] || ""
    readonly property var members: activeFamily
        ? entries.filter(entry => belongsTo(entry, activeFamily)).sort((a, b) => a.word.localeCompare(b.word))
        : []
    readonly property var candidates: {
        if (!creating && !activeFamily)
            return []
        const query = search.text.trim().toLowerCase()
        if (!query && (!creating || !!initialWord))
            return []
        const matching = []
        for (const entry of entries) {
            if (!creating && belongsTo(entry, activeFamily))
                continue
            const senses = entry.senses || []
            const match = senses.find(sense => sense.definition.toLowerCase().includes(query))
            if (!query || entry.word.toLowerCase().includes(query) || match)
                matching.push({ word: entry.word, definition: (match || senses[0])?.definition || "" })
        }
        return matching.sort((a, b) => a.word.localeCompare(b.word))
    }

    function familyKey(name) {
        return name.trim().replace(/\s+/g, " ").toLowerCase()
    }

    function belongsTo(entry, family) {
        const key = familyKey(family)
        return (entry.families || []).some(name => familyKey(name) === key)
    }

    function openFamily(name) {
        creating = false
        selectedFamily = name
        search.clear()
        status = ""
    }

    function startFamily(word) {
        initialWord = word
        nameInput.clear()
        search.clear()
        status = ""
        creating = true
        nameInput.forceActiveFocus()
    }

    function saveMembership(word, family, member) {
        const name = backend.setWordFamily(word, family, member)
        status = name ? "" : qsTr("Could not save the family change. Try again.")
        return name
    }

    function createFamily() {
        if (!initialWord || !nameInput.text.trim())
            return
        if (families.some(name => familyKey(name) === familyKey(nameInput.text))) {
            status = qsTr("A family with that name already exists.")
            return
        }
        const name = saveMembership(initialWord, nameInput.text, true)
        if (name)
            openFamily(name)
    }

    PageHeading {
        width: parent.width
        page: "wordmap"
        title: qsTr("Wordmap")
    }

    RowLayout {
        width: parent.width
        visible: !map.creating

        Dropdown {
            Layout.fillWidth: true
            visible: map.families.length > 0
            model: map.families
            currentIndex: map.families.indexOf(map.activeFamily)
            Accessible.name: qsTr("Word family")
            onActivated: map.openFamily(currentText)
        }

        Button {
            text: qsTr("New family")
            enabled: map.entries.length > 0
            ClickCursor {}
            onClicked: map.startFamily("")
        }
    }

    Label {
        width: parent.width
        visible: !map.creating && !map.activeFamily
        text: map.entries.length ? qsTr("Start a family with a word from your Wordbook.")
            : qsTr("Add words to your Wordbook to start a family.")
        wrapMode: Text.Wrap
    }

    Column {
        width: parent.width
        spacing: 6
        visible: map.creating

        TextField {
            id: nameInput
            width: parent.width
            placeholderText: qsTr("Family name")
            Accessible.name: placeholderText
            maximumLength: 64
            onAccepted: map.createFamily()
        }

        Label {
            width: parent.width
            visible: !!map.initialWord
            text: qsTr("Starting word: %1").arg(map.initialWord)
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
        }

        Row {
            spacing: 8

            Button {
                text: qsTr("Create family")
                enabled: !!map.initialWord && !!nameInput.text.trim()
                ClickCursor {}
                onClicked: map.createFamily()
            }

            Button {
                text: qsTr("Cancel")
                flat: true
                ClickCursor {}
                onClicked: map.openFamily(map.activeFamily)
            }
        }
    }

    TextField {
        id: search
        font.family: lexiconTextFamily
        width: parent.width
        visible: map.creating || !!map.activeFamily
        placeholderText: map.creating
            ? (map.initialWord ? qsTr("Change starting word") : qsTr("Find a starting word"))
            : qsTr("Find words to add by word or definition")
        Accessible.name: placeholderText
        onTextChanged: suggestions.currentIndex = -1
        Keys.onDownPressed: suggestions.step(1)
        Keys.onUpPressed: suggestions.step(-1)
        Keys.onReturnPressed: (event) => {
            event.accepted = !!suggestions.currentItem
            if (event.accepted)
                suggestions.currentItem.clicked()
        }
    }

    NavigableList {
        id: suggestions
        width: parent.width
        height: visible ? Math.min(count, 5) * 58 : 0
        visible: search.visible && count > 0
        clip: true
        model: map.candidates
        currentIndex: -1

        function step(offset) {
            const next = currentIndex < 0 ? (offset > 0 ? 0 : count - 1) : currentIndex + offset
            if (next >= 0 && next < count) {
                currentIndex = next
                Qt.callLater(suggestions.reveal.showItem)
            }
        }


        delegate: ItemDelegate {
            id: suggestion
            required property var modelData
            width: ListView.view.width
            height: 58
            highlighted: ListView.isCurrentItem
            Accessible.name: modelData.word
            ClickCursor {}

            contentItem: Column {
                Label {
                    width: parent.width
                    text: suggestion.modelData.word
                    textFormat: Text.PlainText
                    font.bold: true
                    elide: Text.ElideRight
                }

                Label {
                    width: parent.width
                    text: suggestion.modelData.definition
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    opacity: 0.7
                }
            }

            onClicked: {
                if (map.creating) {
                    map.initialWord = modelData.word
                    search.clear()
                } else {
                    map.saveMembership(modelData.word, map.activeFamily, true)
                }
            }
        }
    }

    Label {
        width: parent.width
        visible: search.visible && !!search.text.trim() && !suggestions.count
        text: qsTr("No matching Wordbook entries.")
        wrapMode: Text.Wrap
    }

    Label {
        width: parent.width
        visible: !!map.status
        text: map.status
        wrapMode: Text.Wrap
    }

    Column {
        width: parent.width
        visible: !map.creating && !!map.activeFamily
        spacing: 2

        Repeater {
            model: parent.visible ? map.members : []
            RowLayout {
                id: memberRow
                required property var modelData
                width: parent.width

                ItemDelegate {
                    Layout.fillWidth: true
                    Accessible.name: memberRow.modelData.word
                    ClickCursor {}
                    contentItem: Label {
                        text: memberRow.modelData.word
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                    }
                    onClicked: map.wordRequested(memberRow.modelData.word)
                }

                ToolButton {
                    icon.source: "qrc:/icons/clear.svg"
                    display: AbstractButton.IconOnly
                    Accessible.name: qsTr("Remove %1 from family").arg(memberRow.modelData.word)
                    ClickCursor {}
                    HoverTip {
                        text: parent.Accessible.name
                        visible: parent.hovered
                    }
                    onClicked: map.saveMembership(memberRow.modelData.word, map.activeFamily, false)
                }
            }
        }
    }
}
