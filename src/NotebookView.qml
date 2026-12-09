import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Dialogs
import QtQuick.Effects
import QtQuick.Layouts
import "Frequency.js" as Frequency
import "Typography.js" as Typography

Column {
    id: notebook
    required property QtObject sentenceEditors
    property string selectedWord: ""
    property real viewportHeight: 0
    property int headingSearchGap: 16
    readonly property bool compact: width < 490
    readonly property int listWordSize: Typography.sectionLabelSize + 1
    readonly property color deleteColor: "#ff777e"
    signal lookupRequested(string word)
    signal wordLinkActivated(string word)
    signal familyRequested(string family)
    signal startFamilyRequested(string word)

    function confirmDelete(word) {
        deleteDialog.showFor(word)
    }

    property alias modelSettings: modelSettings
    readonly property bool settingsOpen: settingsDialog.visible
    readonly property bool wordNavigationAvailable: !order.activeFocus && !order.popup.visible && !searchFilters.visible

    function releaseToolbarFocusAt(item, position) {
        if (notebookSearch.activeFocus && !notebookSearch.contains(notebookSearch.mapFromItem(item, position)))
            notebookSearch.focus = false
        const popupContent = order.popup.visible ? order.popup.contentItem : null
        if (order.activeFocus && !order.contains(order.mapFromItem(item, position))
                && !(popupContent && popupContent.contains(popupContent.mapFromItem(item, position))))
            order.focus = false
    }

    function openWord(word) {
        if (goldOnly && !(sentenceCounts.get(word) >= goldThreshold))
            goldOnly = false
        if (!matchingEntries.some(entry => entry.word === word))
            notebookSearch.clear()
        selectedWord = word
        Qt.callLater(wordList.reveal.showItem)
    }

    function stepWord(delta) {
        const rows = sortByRarity ? listRows.filter(row => !foldedRarity[row.tier]) : listRows
        const index = rows.findIndex(row => row.word === entry?.word)
        const next = index < 0 ? (delta > 0 ? 0 : rows.length - 1) : index + delta
        if (next >= 0 && next < rows.length)
            openWord(rows[next].word)
    }

    function openSettings(section) {
        if (section !== undefined)
            settingsDialog.section = section
        backend.clearSuggestions()
        settingsDialog.open()
    }

    readonly property bool sortByRarity: order.currentIndex === 3
    readonly property int rarityNameInset: 24
    readonly property int rarityHeadingHeight: 31
    readonly property int raritySectionGap: 16
    readonly property int raritySectionCount: sortByRarity ? words.filter(item => item.sectionStart).length : 0
    property var foldedRarity: ({})
    readonly property var listRows: sortByRarity
        ? words.filter(row => row.sectionStart || !foldedRarity[row.tier]) : words
    readonly property int visibleWordCount: sortByRarity
        ? listRows.filter(row => !foldedRarity[row.tier]).length : listRows.length

    function toggleRarity(tier) {
        const updated = Object.assign({}, foldedRarity)
        updated[tier] = !updated[tier]
        foldedRarity = updated
    }

    property int frequencyRevision: 0
    property var pendingWords: []
    property string pendingWord: ""
    property string transferStatus: ""
    property bool searchWords: true
    property bool searchDefinitions: true
    property bool searchSentences: true
    property bool searchTags: true
    readonly property bool searchAllFields: searchWords && searchDefinitions && searchSentences && searchTags
    readonly property bool searchAnyField: searchWords || searchDefinitions || searchSentences || searchTags

    readonly property var savedEntries: Array.from(backend.notebook)
    readonly property var savedWords: savedEntries.map(entry => entry.word).sort()
    readonly property var sentenceCounts: new Map(savedEntries.map(entry => [entry.word,
        (entry.senses || []).reduce((total, sense) => total + (sense.sentences || []).length, 0)]))
    property bool goldOnly: false
    readonly property int goldThreshold: 5
    readonly property int goldCount: Array.from(sentenceCounts.values())
        .filter(count => count >= goldThreshold).length
    property int wordFormsRevision: 0
    property int wordFormsFailures: 0

    readonly property var linkTargets: {
        wordFormsRevision
        const exact = new Map(savedWords.map(word => [word.toLowerCase(), word]))
        const forms = new Map()
        for (const word of savedWords) {
            for (const form of backend.savedWordForms(word)) {
                const key = form.toLowerCase()
                if (!key || exact.has(key))
                    continue
                if (!forms.has(key))
                    forms.set(key, word)
                else if (forms.get(key) !== word)
                    forms.set(key, null)
            }
        }
        for (const [form, word] of forms) {
            if (word)
                exact.set(form, word)
        }
        return exact
    }
    readonly property string linkSignature: Qt.md5(JSON.stringify(Array.from(linkTargets)))

    readonly property var wordsBySentence: {
        const index = new Map()
        for (const entry of savedEntries) {
            for (const sense of entry.senses || []) {
                for (const sentence of sense.sentences || []) {
                    if (!index.has(sentence))
                        index.set(sentence, new Set())
                    index.get(sentence).add(entry.word)
                }
            }
        }
        return index
    }

    readonly property string query: notebookSearch.text.trim()
    readonly property var searchPattern: query.length
        ? new RegExp(query.replace(/[.*+?^${}()|[\]\\]/g, "\\$&"), "i") : null

    function matchingText(entry) {
        if (!searchPattern)
            return ""
        const senses = entry.senses || []
        if (searchDefinitions) {
            const definition = senses.find(sense => searchPattern.test(sense.definition))
            if (definition)
                return definition.definition
        }
        if (searchSentences) {
            for (const sense of senses) {
                const sentence = (sense.sentences || []).find(text => searchPattern.test(text))
                if (sentence)
                    return sentence
            }
        }
        if (searchTags) {
            const family = (entry.families || []).find(name => searchPattern.test(name))
            if (family)
                return family
            frequencyRevision
            const share = backend.wordFrequency(entry.word)
            if (share > 0 || Frequency.isPhrase(entry.word)) {
                const rarity = Frequency.label(Frequency.tier(entry.word, share))
                if (searchPattern.test(rarity))
                    return rarity
            }
        }
        return ""
    }

    function highlightedText(text) {
        const escape = value => value.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/\r?\n/g, "<br>")
        if (!searchPattern)
            return escape(text)

        const matches = new RegExp(searchPattern.source, "gi")
        let result = ""
        let offset = 0
        let match
        while ((match = matches.exec(text)) !== null) {
            result += escape(text.slice(offset, match.index))
            result += '<b><font color="#ffd37b">' + escape(match[0]) + '</font></b>'
            offset = matches.lastIndex
        }
        return result + escape(text.slice(offset))
    }

    function searchPreview(word) {
        const entry = matchingEntries.find(item => item.word === word)
        const text = entry && matchingText(entry)
        if (!text)
            return ""
        const start = Math.max(0, text.search(searchPattern) - 12)
        return (start ? "…" : "") + highlightedText(text.slice(start))
    }

    readonly property var matchingEntries: {
        const candidates = goldOnly
            ? savedEntries.filter(entry => sentenceCounts.get(entry.word) >= goldThreshold)
            : savedEntries
        return searchPattern
            ? candidates.filter(entry => (searchWords && searchPattern.test(entry.word)) || matchingText(entry))
            : candidates
    }
    readonly property bool sideBySide: !compact
    readonly property int wordListGap: 18
    readonly property real wordListWidth: Math.min(186, width * 0.32)

    readonly property var words: {
        const entries = matchingEntries.slice()
        if (order.currentIndex === 1)
            entries.sort((a, b) => (b.created || "").localeCompare(a.created || ""))

        if (order.currentIndex === 2)
            entries.sort((a, b) => a.word.toLocaleLowerCase().localeCompare(b.word.toLocaleLowerCase()))

        if (order.currentIndex === 4)
            entries.sort((a, b) => sentenceCounts.get(b.word) - sentenceCounts.get(a.word))

        if (sortByRarity) {
            frequencyRevision
            const tierCounts = []
            const ranked = entries.map(entry => {
                const share = backend.wordFrequency(entry.word)
                const tier = Frequency.tier(entry.word, share)
                tierCounts[tier] = (tierCounts[tier] || 0) + 1
                return { word: entry.word, share: share, tier: tier }
            })
            ranked.sort((a, b) => a.tier - b.tier || a.share - b.share
                || a.word.toLowerCase().localeCompare(b.word.toLowerCase()))
            return ranked.map((item, i) => ({
                word: item.word,
                tier: item.tier,
                tierCount: tierCounts[item.tier],
                sectionStart: i === 0 || ranked[i - 1].tier !== item.tier
            }))
        }

        return entries
    }

    readonly property var entry: matchingEntries.find(item =>
        item.word.toLowerCase() === selectedWord.toLowerCase())
        || matchingEntries.find(item => searchWords && query && item.word.toLowerCase() === query.toLowerCase())
        || (query && words.length ? matchingEntries.find(item => item.word === words[0].word)
                                  : matchingEntries[0])
        || null

    function queueFrequencies() {
        pendingWords = savedEntries.map(item => item.word)
        if (!pendingWord.length && pendingWords.length)
            rarityLookup.restart()
    }

    Component.onCompleted: queueFrequencies()
    onVisibleChanged: {
        if (visible)
            queueFrequencies()
    }
    onSavedEntriesChanged: queueFrequencies()

    Connections {
        target: backend
        function onWordFormsScanFinished(failures) {
            notebook.wordFormsRevision++
            notebook.wordFormsFailures = failures
        }

        function onWordFrequencyChanged(word) {
            if (notebook.sortByRarity)
                notebook.frequencyRevision++
            if (word === notebook.pendingWord) {
                notebook.pendingWord = ""
                if (notebook.pendingWords.length)
                    rarityLookup.restart()
            }
        }
    }

    Timer {
        id: rarityLookup
        interval: 350
        onTriggered: {
            while (notebook.pendingWords.length) {
                const word = notebook.pendingWords[0]
                notebook.pendingWords = notebook.pendingWords.slice(1)
                if (backend.requestWordFrequency(word)) {
                    notebook.pendingWord = word.trim().replace(/\s+/g, " ").toLowerCase()
                    return
                }
            }
        }
    }

    spacing: notebook.headingSearchGap

    Column {
        width: notebook.width
        spacing: notebook.headingSearchGap

        PageHeading {
            width: parent.width
            page: "wordbook"
            title: qsTr("Wordbook")
        }

        RowLayout {
            id: searchRow
            width: notebook.width
            visible: notebook.savedEntries.length > 0
            spacing: 6
            readonly property int controlFontSize: Typography.scaled(15, backend.fontSizePercent, Window.window)

            TextField {
                id: notebookSearch
                font.family: lexiconTextFamily
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.preferredWidth: notebook.width * (notebook.compact ? 0.65 : 0.42)
                Layout.maximumWidth: Layout.preferredWidth
                Layout.preferredHeight: order.implicitHeight
                font.pixelSize: searchRow.controlFontSize
                topPadding: 4
                bottomPadding: 4
                leftPadding: searchIcon.width + 12
                rightPadding: clearNotebookSearch.visible ? clearNotebookSearch.width + 4 : 8
                placeholderText: qsTr("Search")
                Accessible.name: qsTr("Search wordbook")
                selectByMouse: true

                Image {
                    id: searchIcon
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 14
                    height: 14
                    source: "qrc:/icons/search.svg"
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: theme.tintedGray("#b8b8c4", theme.accent)
                    }
                }

                ToolButton {
                    ClickCursor {}
                    id: clearNotebookSearch
                    anchors.right: parent.right
                    anchors.rightMargin: 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: 28
                    height: 28
                    visible: notebookSearch.text.length > 0
                    focusPolicy: Qt.TabFocus
                    display: AbstractButton.IconOnly
                    icon.source: "qrc:/icons/clear.svg"
                    icon.width: 14
                    icon.height: 14
                    Accessible.name: qsTr("Clear wordbook search")
                    HoverTip {
                        text: parent.Accessible.name
                        visible: parent.hovered
                    }
                    onClicked: {
                        notebookSearch.clear()
                        notebookSearch.forceActiveFocus()
                    }
                }
            }

            ToolButton {
                id: filterSearch
                Layout.preferredWidth: 34
                Layout.preferredHeight: order.implicitHeight
                display: AbstractButton.IconOnly
                icon.source: "qrc:/icons/filter.svg"
                icon.width: 18
                icon.height: 18
                icon.color: notebook.searchAllFields ? "#b8b8c4" : theme.accent
                Accessible.name: qsTr("Filter wordbook search")
                ClickCursor {}
                HoverTip {
                    text: parent.Accessible.name
                    visible: parent.hovered && !searchFilters.visible
                }
                onClicked: searchFilters.visible ? searchFilters.close() : searchFilters.open()

                Popup {
                    id: searchFilters
                    x: parent.width - width
                    y: parent.height + 4
                    margins: 8
                    padding: 8
                    focus: true
                    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent

                    contentItem: ColumnLayout {
                        spacing: 2
                        SettingsCheckBox {
                            Layout.fillWidth: true
                            text: qsTr("Words")
                            checked: notebook.searchWords
                            onToggled: notebook.searchWords = checked
                        }
                        SettingsCheckBox {
                            Layout.fillWidth: true
                            text: qsTr("Definitions")
                            checked: notebook.searchDefinitions
                            onToggled: notebook.searchDefinitions = checked
                        }
                        SettingsCheckBox {
                            Layout.fillWidth: true
                            text: qsTr("Saved sentences")
                            checked: notebook.searchSentences
                            onToggled: notebook.searchSentences = checked
                        }
                        SettingsCheckBox {
                            Layout.fillWidth: true
                            text: qsTr("Tag")
                            checked: notebook.searchTags
                            onToggled: notebook.searchTags = checked
                        }
                    }
                }
            }

            Item {
                Layout.fillWidth: true
            }

            Label {
                visible: !notebook.compact
                text: qsTr("Sort by")
                font.pixelSize: searchRow.controlFontSize
                Layout.rightMargin: 7
            }

            Dropdown {
                id: order
                objectName: "wordbookSort"
                currentIndex: backend.wordbookSortOrder
                onActivated: backend.wordbookSortOrder = currentIndex
                visible: !notebook.compact
                implicitWidth: Math.max(76, Math.ceil(widestLabel) + leftPadding + rightPadding)
                implicitHeight: 34
                padding: 4
                readonly property int indicatorGap: 6
                readonly property int leadingPadding: 11
                readonly property int indicatorInset: 10
                leftPadding: mirrored ? indicatorInset + indicator.width + indicatorGap : leadingPadding
                rightPadding: mirrored ? leadingPadding : indicatorInset + indicator.width + indicatorGap
                font.pixelSize: searchRow.controlFontSize
                model: [qsTr("Recently"), qsTr("Date"), qsTr("A-Z"), qsTr("Rarity"), qsTr("Sentence count")]
                Accessible.name: qsTr("Sort words")

                readonly property real widestLabel: Math.max(...model.map(label => sortFont.advanceWidth(label)))

                FontMetrics {
                    id: sortFont
                    font: order.font
                }

                chevronSize: Qt.size(18, 18)
                chevronInset: indicatorInset

                contentItem: Label {
                    text: order.displayText
                    font: order.font
                    horizontalAlignment: order.mirrored ? Text.AlignRight : Text.AlignLeft
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }
    }

    Item {
        width: notebook.width
        height: Math.max(0, notebook.viewportHeight - y)
        visible: notebook.savedEntries.length === 0

        Column {
            anchors.centerIn: parent
            spacing: 8

            Image {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 48
                height: 48
                source: "qrc:/icons/empty-box.svg"
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization: 1
                    colorizationColor: theme.tintedGray("#9898a2", theme.accent)
                }
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Empty")
                color: "#9898a2"
                font.pixelSize: Typography.scaled(Typography.sectionLabelSize, backend.fontSizePercent, Window.window)
            }
        }
    }

    component SettingsCheckBox: CheckBox {
        id: checkBox
        ClickCursor {}

        indicator: Rectangle {
            x: checkBox.mirrored ? checkBox.width - width - checkBox.rightPadding
                : checkBox.leftPadding
            y: (checkBox.height - height) / 2
            implicitWidth: 19
            implicitHeight: 19
            radius: 2
            color: "transparent"
            border.color: checkBox.checked || checkBox.visualFocus ? theme.accent : "#9898a2"

            Canvas {
                anchors.centerIn: parent
                width: 11
                height: 11
                visible: checkBox.checked
                property color strokeColor: theme.accent
                onStrokeColorChanged: requestPaint()

                onPaint: {
                    const ctx = getContext("2d")
                    ctx.reset()
                    ctx.strokeStyle = strokeColor
                    ctx.lineWidth = 1.5
                    ctx.lineCap = "round"
                    ctx.beginPath()
                    ctx.moveTo(2, 2)
                    ctx.lineTo(9, 9)
                    ctx.moveTo(9, 2)
                    ctx.lineTo(2, 9)
                    ctx.stroke()
                }
            }
        }
    }

    Dialog {
        id: settingsDialog
        objectName: "settingsDialog"
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(580, parent.width - 24)
        height: Math.min(400, parent.height - 24)
        title: qsTr("Settings")
        modal: true
        standardButtons: Dialog.Close

        readonly property bool motionEnabled: backend.animationsEnabled
            && (Application.styleHints.accessibility?.motionPreference ?? 0) !== (Qt.MotionPreference?.ReducedMotion ?? 1)
        readonly property color navigationAccent: theme.accent

        property int section: 0
        readonly property var sections: [
            { label: qsTr("Sync"), title: qsTr("GitHub sync"), icon: "cloud" },
            { label: qsTr("Data"), icon: "folder" },
            { label: qsTr("Shortcuts"), icon: "keyboard" },
            { label: qsTr("Appearance"), icon: "palette" },
            { label: qsTr("AI Model"), title: qsTr("Model settings"), icon: "robot" },
            { label: qsTr("Updates"), icon: "update" },
            { label: qsTr("Dictionaries"), icon: "dictionary" }
        ]
        onOpened: {
            settingsSections.itemAt(section)?.forceActiveFocus(Qt.OtherFocusReason)
            Qt.callLater(settingsReveal.showItem)
        }
        onSectionChanged: {
            settingsPageHint.stop()
            settingsPage.contentItem.contentY = 0
            Qt.callLater(settingsReveal.showItem)
        }

        contentItem: RowLayout {
            spacing: 12

            ScrollView {
                id: settingsNavigation
                clip: true
                Layout.preferredWidth: settingsDialog.width < 400 ? 122 : 150
                Layout.fillHeight: true
                contentWidth: availableWidth
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                Column {
                    id: settingsItems
                    width: settingsNavigation.availableWidth

                    Repeater {
                        id: settingsSections
                        model: settingsDialog.sections

                        ItemDelegate {
                            id: settingsItem
                            readonly property bool selected: index === settingsDialog.section
                            property color labelColor: selected ? settingsDialog.navigationAccent : "#e9e9ec"
                            ClickCursor {}
                            required property int index
                            required property var modelData
                            width: parent.width
                            text: modelData.label
                            icon.source: modelData.icon ? "qrc:/icons/" + modelData.icon + ".svg" : ""
                            icon.color: selected ? settingsDialog.navigationAccent : theme.tintedGray("#b8b8c4", theme.accent)
                            Material.foreground: settingsItem.labelColor

                            Behavior on icon.color {
                                enabled: settingsDialog.motionEnabled
                                ColorAnimation { duration: 165; easing.type: Easing.OutCubic }
                            }

                            Behavior on labelColor {
                                enabled: settingsDialog.motionEnabled
                                ColorAnimation { duration: 165; easing.type: Easing.OutCubic }
                            }
                            icon.width: 17
                            icon.height: 17
                            spacing: 8
                            leftPadding: modelData.icon ? padding : padding + icon.width + spacing
                            Accessible.selected: selected
                            onClicked: {
                                settingsDialog.section = index
                                forceActiveFocus()
                            }

                            background: NavigationBackground {
                                id: settingsFill
                                implicitHeight: settingsItem.Material.delegateHeight
                                radius: Math.min(6, theme.radius)
                                motionEnabled: settingsDialog.motionEnabled
                                pressed: settingsItem.down
                                hoverActive: settingsItem.hovered || settingsItem.visualFocus
                                ink: settingsItem.Material.rippleColor
                                selected: settingsItem.selected
                                selectionInk: settingsDialog.Material.listHighlightColor

                                Rectangle {
                                    anchors.fill: parent
                                    anchors.margins: 2
                                    radius: Math.min(6, theme.radius)
                                    color: "transparent"
                                    border.color: settingsDialog.navigationAccent
                                    opacity: settingsFill.selectionOpacity
                                }
                            }
                            Keys.onReturnPressed: clicked()
                            Keys.onUpPressed: step(-1)
                            Keys.onDownPressed: step(1)

                            function step(offset) {
                                const next = settingsSections.itemAt(index + offset)
                                if (next)
                                    next.clicked()
                            }
                        }
                    }
                }

                ListReveal {
                    id: settingsReveal
                    view: settingsNavigation.contentItem
                    item: settingsDialog.section < settingsSections.count
                        ? settingsSections.itemAt(settingsDialog.section) : null
                }
            }

            ScrollView {
                id: settingsPage
                clip: true
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: availableWidth
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                ColumnLayout {
                    width: settingsPage.availableWidth
                    spacing: 8

                    Label {
                        Layout.fillWidth: true
                        text: {
                            const section = settingsDialog.sections[settingsDialog.section]
                            return section.title ?? section.label
                        }
                        font.pixelSize: Typography.scaled(19, backend.fontSizePercent, Window.window)
                        font.weight: Font.DemiBold
                        wrapMode: Text.Wrap
                    }

                    ColumnLayout {
                        visible: settingsDialog.section === 0
                        Layout.fillWidth: true

                        Button {
                            ClickCursor {}
                            text: backend.githubSyncEnabled ? qsTr("Sync now") : qsTr("Connect GitHub")
                            enabled: !backend.githubSyncBusy
                            onClicked: {
                                if (backend.githubSyncEnabled || Qt.platform.os === "windows")
                                    backend.syncWithGitHub()
                                else
                                    githubConnectDialog.open()
                            }
                        }

                        Button {
                            ClickCursor {}
                            text: qsTr("Disconnect")
                            visible: backend.githubSyncEnabled
                            enabled: !backend.githubSyncBusy
                            onClicked: backend.disconnectGitHub()
                        }

                        Label {
                            Layout.fillWidth: true
                            visible: text.length > 0
                            text: backend.githubSyncStatus
                            wrapMode: Text.Wrap
                        }

                        Button {
                            ClickCursor {}
                            text: qsTr("Keep this device’s version")
                            visible: backend.githubSyncConflict.length > 0
                            enabled: !backend.githubSyncBusy
                            onClicked: backend.resolveGitHubConflict(true)
                        }

                        Button {
                            ClickCursor {}
                            text: qsTr("Keep GitHub version")
                            visible: backend.githubSyncConflict.length > 0
                            enabled: !backend.githubSyncBusy
                            onClicked: backend.resolveGitHubConflict(false)
                        }
                    }

                    ColumnLayout {
                        visible: settingsDialog.section === 1
                        Layout.fillWidth: true

                        Button {
                            ClickCursor {}
                            text: qsTr("Import wordbook")
                            onClicked: importDialog.open()
                        }

                        Button {
                            ClickCursor {}
                            text: qsTr("Export wordbook")
                            enabled: notebook.entry !== null && !notebook.pendingWords.length && !notebook.pendingWord.length
                            onClicked: downloadDialog.open()
                        }

                        Label {
                            Layout.fillWidth: true
                            visible: text.length > 0
                            text: notebook.pendingWords.length || notebook.pendingWord.length
                                ? qsTr("Fetching word rarity…") : notebook.transferStatus
                            wrapMode: Text.Wrap
                        }
                    }
                    ModelSettings {
                        id: modelSettings
                        Layout.fillWidth: true
                        visible: settingsDialog.section === 4
                        onSetupRequested: notebook.openSettings(4)
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        visible: settingsDialog.section === 5

                        SettingsCheckBox {
                            id: backgroundUpdates
                            Layout.fillWidth: true
                            text: qsTr("Auto update in the background")
                            checked: backend.automaticUpdates
                            onToggled: backend.automaticUpdates = checked
                        }

                        Label {
                            text: qsTr("Update download source")
                        }

                        Dropdown {
                            Layout.fillWidth: true
                            Accessible.name: qsTr("Update download source")
                            model: [qsTr("GitHub"), qsTr("GH-Proxy mirror")]
                            currentIndex: backend.preferUpdateMirror ? 1 : 0
                            onActivated: (index) => backend.preferUpdateMirror = index === 1
                        }

                        Label {
                            Layout.fillWidth: true
                            visible: Qt.platform.os === "linux" && backgroundUpdates.checked
                            text: qsTr("System-managed installations still need authorization.")
                            wrapMode: Text.Wrap
                        }

                        Button {
                            ClickCursor {}
                            text: qsTr("Check for updates")
                            enabled: !backend.checkingForUpdates && !backend.installingUpdate && !backend.updatePending
                            onClicked: backend.checkForUpdates(true)
                        }

                        Label {
                            Layout.fillWidth: true
                            visible: text.length > 0
                            text: backend.updateStatus
                            wrapMode: Text.Wrap
                        }

                        UpdateProgress {
                            Layout.fillWidth: true
                        }
                    }

                    ColumnLayout {
                        visible: settingsDialog.section === 6
                        Layout.fillWidth: true
                        spacing: 2

                        Repeater {
                            model: backend.sources

                            SettingsCheckBox {
                                required property var modelData
                                Layout.fillWidth: true
                                text: modelData.name
                                checked: backend.enabledSources.some(source => source.id === modelData.id)
                                onToggled: backend.setDictionaryEnabled(modelData.id, checked)
                            }
                        }
                    }

                    ShortcutSettings {
                        Layout.fillWidth: true
                        visible: settingsDialog.section === 2
                    }

                    ColumnLayout {
                        visible: settingsDialog.section === 3
                        Layout.fillWidth: true

                        Label {
                            text: qsTr("Accent color")
                        }

                        RowLayout {
                            Layout.fillWidth: true

                            Rectangle {
                                Layout.preferredWidth: 20
                                Layout.preferredHeight: 20
                                radius: 4
                                color: theme.accent
                                border.color: "#777781"
                            }

                            Dropdown {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                Accessible.name: qsTr("Accent color")
                                textRole: "label"
                                valueRole: "color"
                                model: [
                                    { label: qsTr("System"), color: "" },
                                    { label: qsTr("White"), color: "#F4F4F5" },
                                    { label: qsTr("Amber"), color: "#FFD60A" },
                                    { label: qsTr("Coral"), color: "#FFA28A" },
                                    { label: qsTr("Mint"), color: "#9FE5C2" },
                                    { label: qsTr("Sky blue"), color: "#9CCFFF" },
                                    { label: qsTr("Lavender"), color: "#CEB4FF" }
                                ]
                                currentValue: backend.accentOverride
                                onActivated: backend.accentOverride = currentValue
                            }
                        }

                        Label {
                            Layout.topMargin: 8
                            text: qsTr("Font size")
                        }

                        Slider {
                            id: fontSizeSlider
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            from: 70
                            to: 130
                            stepSize: 10
                            snapMode: Slider.SnapAlways
                            value: backend.fontSizePercent
                            onMoved: backend.fontSizePercent = Math.round(value)
                            Accessible.name: qsTr("Font size")
                            Accessible.description: qsTr("Default size is 100 percent.")
                            ClickCursor {}

                            background: Item {
                                x: fontSizeSlider.leftPadding
                                y: (fontSizeSlider.height - height) / 2
                                width: fontSizeSlider.availableWidth
                                implicitHeight: 12

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: fontSizeSlider.handle.width / 2
                                    width: Math.max(0, parent.width - fontSizeSlider.handle.width)
                                    height: 2
                                    color: "#7a7a84"
                                }

                                Repeater {
                                    id: fontSizeTicks
                                    model: (fontSizeSlider.to - fontSizeSlider.from) / fontSizeSlider.stepSize + 1

                                    Rectangle {
                                        required property int index
                                        readonly property bool defaultTick:
                                            fontSizeSlider.from + index * fontSizeSlider.stepSize === 100
                                        x: fontSizeSlider.handle.width / 2
                                            + index * (parent.width - fontSizeSlider.handle.width) / (fontSizeTicks.count - 1) - width / 2
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 2
                                        height: defaultTick ? 12 : 8
                                        color: defaultTick ? theme.accent : "#90909b"
                                    }
                                }
                            }
                        }

                        Label {
                            Layout.alignment: Qt.AlignHCenter
                            text: qsTr("Default")
                            color: backend.fontSizePercent === 100 ? theme.accent : "#9898a2"
                        }

                        Switch {
                            objectName: "animationsSwitch"
                            ClickCursor {}
                            Layout.topMargin: 8
                            text: qsTr("Animations")
                            Accessible.description: qsTr("Animate changes between words.")
                            checked: backend.animationsEnabled
                            onToggled: backend.animationsEnabled = checked
                        }
                    }
                }
            }

            SettingsScrollHint {
                id: settingsPageHint
                objectName: "settingsScrollHint"
                scrollView: settingsPage
                backgroundColor: settingsDialog.background.color
            }

            SettingsScrollHint {
                objectName: "settingsNavigationHint"
                scrollView: settingsNavigation
                backgroundColor: settingsDialog.background.color
            }

        }
    }

    Dialog {
        id: githubConnectDialog
        objectName: "githubSignInDialog"
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(420, parent.width - 24)
        title: qsTr("Connect GitHub")
        modal: true
        onAccepted: backend.syncWithGitHub()

        footer: DialogButtonBox {
            Button {
                ClickCursor {}
                text: qsTr("Sign in with GitHub")
                DialogButtonBox.buttonRole: DialogButtonBox.AcceptRole
            }
            standardButtons: DialogButtonBox.Cancel
        }

        Label {
            width: parent.width
            wrapMode: Text.Wrap
            text: qsTr("Lexicon uses GitHub CLI to sign in and sync your wordbook and recent lookups to a private repository named lexicon-notebook.")
        }
    }

    Dialog {
        id: githubDeviceDialog
        objectName: "githubDeviceDialog"
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(420, parent.width - 24)
        title: qsTr("GitHub sign-in")
        modal: true
        closePolicy: Popup.NoAutoClose
        property bool browserOpened: false
        onClosed: clipboardFeedback.stop()

        Connections {
            target: backend
            function onGithubSyncChanged() {
                if (!backend.githubLoginActive) {
                    githubDeviceDialog.browserOpened = false
                    if (githubDeviceDialog.visible)
                        githubDeviceDialog.close()
                    return
                }

                if (!githubDeviceDialog.visible)
                    githubDeviceDialog.open()
                if (Qt.platform.os === "windows" && backend.githubLoginUrl.length
                        && !githubDeviceDialog.browserOpened) {
                    githubDeviceDialog.browserOpened = true
                    Qt.openUrlExternally(backend.githubLoginUrl)
                }
            }
        }

        ColumnLayout {
            width: parent.width
            spacing: 8

            Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: backend.githubLoginCode.length
                    ? (Qt.platform.os === "windows"
                        ? qsTr("Enter this device code in the browser to approve sign-in.")
                        : qsTr("Copy this device activation code, then enter it on GitHub."))
                    : backend.githubLoginUrl.length
                        ? qsTr("Open GitHub to approve sign-in.")
                        : qsTr("Waiting for GitHub to provide sign-in instructions…")
            }

            RowLayout {
                Layout.fillWidth: true
                visible: backend.githubLoginCode.length > 0

                TextField {
                    id: deviceCode
                    objectName: "githubDeviceCode"
                    Layout.fillWidth: true
                    text: backend.githubLoginCode
                    readOnly: true
                    selectByMouse: true
                    font.bold: true
                    Accessible.name: qsTr("GitHub device activation code")
                }

                Button {
                    ClickCursor {}
                    text: clipboardFeedback.running ? qsTr("Copied") : qsTr("Copy code")
                    onClicked: {
                        deviceCode.selectAll()
                        deviceCode.copy()
                        clipboardFeedback.restart()
                    }
                }

                Timer {
                    id: clipboardFeedback
                    interval: 2000
                }
            }
        }

        footer: DialogButtonBox {
            Button {
                ClickCursor {}
                text: qsTr("Open GitHub")
                enabled: backend.githubLoginUrl.length > 0
                onClicked: Qt.openUrlExternally(backend.githubLoginUrl)
            }

            Button {
                ClickCursor {}
                text: qsTr("Cancel")
                onClicked: backend.cancelGitHubSignIn()
            }
        }
    }

    FileDialog {
        id: importDialog
        title: qsTr("Import wordbook")
        nameFilters: [qsTr("JSON files (*.json)")]
        onAccepted: notebook.transferStatus = backend.importNotebook(selectedFile)
            ? qsTr("Wordbook imported.") : qsTr("Could not import the wordbook.")
    }

    FileDialog {
        id: downloadDialog
        title: qsTr("Export wordbook")
        fileMode: FileDialog.SaveFile
        nameFilters: [qsTr("JSON files (*.json)")]
        defaultSuffix: "json"
        onAccepted: {
            const entries = notebook.savedEntries.map(entry => {
                const share = backend.wordFrequency(entry.word)
                const tier = Frequency.tier(entry.word, share)
                return Object.assign({}, entry, {
                    rarity: Frequency.label(tier),
                    frequency: share > 0 ? share : null,
                    frequencyYear: backend.frequencyYear
                })
            })
            notebook.transferStatus = backend.exportNotebook(selectedFile, entries)
                ? qsTr("Wordbook exported.") : qsTr("Could not download the wordbook.")
        }
    }

    Label {
        width: notebook.width
        visible: (!!notebook.searchPattern || notebook.goldOnly)
            && !notebook.matchingEntries.length && notebook.savedEntries.length > 0
        text: !notebook.searchAnyField && notebook.searchPattern
            ? qsTr("Choose at least one search field in the filter.")
            : notebook.goldOnly ? qsTr("No matching golden words.") : qsTr("No matching Wordbook entries.")
        wrapMode: Text.Wrap
    }

    GridLayout {
        id: wordPanels
        width: notebook.width
        height: Math.max(0, notebook.viewportHeight - y
            - (wordFormsStatus.visible ? wordFormsStatus.height + notebook.spacing : 0))
        columns: notebook.sideBySide ? 2 : 1
        visible: notebook.entry !== null || notebook.goldOnly
        columnSpacing: notebook.wordListGap
        rowSpacing: 12

        Item {
            Layout.fillHeight: notebook.sideBySide
            Layout.fillWidth: notebook.compact
            Layout.preferredWidth: notebook.wordListWidth
            Layout.preferredHeight: Math.min(notebook.compact
                ? Math.max(0, wordPanels.height - recordedStatus.height) * 0.38 + recordedStatus.height
                : wordPanels.height,
                Math.max(wordList.contentHeight, notebook.visibleWordCount * wordList.resultHeight
                    + notebook.raritySectionCount * notebook.rarityHeadingHeight
                    + Math.max(0, notebook.raritySectionCount - 1) * notebook.raritySectionGap)
                    + recordedStatus.height + 4)
            Layout.alignment: Qt.AlignTop

            NavigableList {
                id: wordList
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: Math.max(0, parent.height - recordedStatus.height - 4)
                readonly property int resultHeight: notebook.searchPattern ? 96 : 48
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: notebook.listRows
                readonly property int selectionIndex: notebook.entry
                    ? notebook.listRows.findIndex(row => row.word === notebook.entry.word) : -1

                function syncSelection() {
                    currentIndex = selectionIndex
                }

                onSelectionIndexChanged: syncSelection()
                onModelChanged: Qt.callLater(syncSelection)
                onCurrentItemChanged: Qt.callLater(wordList.reveal.showItem)
                onVisibleChanged: if (visible) Qt.callLater(wordList.reveal.showItem)

                highlight: Rectangle {
                    objectName: "wordSelectionLine"
                    readonly property Item row: wordList.currentItem
                    visible: !!row?.selectionVisible && row.modelData.word === notebook.entry?.word
                    x: row?.selectionX ?? 0
                    y: row ? row.y + row.selectionY : 0
                    width: 3
                    height: row?.selectionHeight ?? 0
                    radius: 1
                    z: 2
                    color: row?.selectionColor ?? "transparent"

                    Behavior on y {
                        enabled: wordList.reveal.motionEnabled && wordList.visible
                        NumberAnimation { duration: 190; easing.type: Easing.OutCubic }
                    }
                }

                delegate: Column {
                    id: listRow
                    required property var modelData
                    required property int index
                    width: ListView.view.width
                    readonly property bool selectionVisible: wordItem.visible
                    readonly property real selectionX: Math.max(1, (wordItem.leftPadding - 3) / 2)
                    readonly property real selectionY: wordItem.y + wordItem.contentItem.y + listContent.y
                        + (listHeadword.height - selectionHeight) / 2
                    readonly property real selectionHeight: Math.max(28, listHeadword.height + 6)
                    readonly property color selectionColor: wordItem.headwordColor

                    Item {
                        id: rarityHeading
                        readonly property int sectionGap: listRow.index > 0 ? notebook.raritySectionGap : 0
                        visible: notebook.sortByRarity && listRow.modelData.sectionStart === true
                        width: parent.width
                        height: notebook.rarityHeadingHeight + sectionGap

                        RowLayout {
                            id: categoryHeading
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.topMargin: rarityHeading.sectionGap
                            height: notebook.rarityHeadingHeight - 3
                            spacing: 4

                            ToolButton {
                                ClickCursor {}
                                readonly property bool folded: !!notebook.foldedRarity[listRow.modelData.tier]
                                text: folded ? "+" : "−"
                                hoverEnabled: true
                                Material.foreground: hovered ? "#ffffff" : "#b8b8c4"
                                font.pixelSize: Typography.scaled(Math.round(Typography.sectionLabelSize * 1.2), backend.fontSizePercent, Window.window)
                                leftPadding: 0
                                rightPadding: 0
                                Layout.preferredWidth: notebook.rarityNameInset - categoryHeading.spacing
                                Layout.preferredHeight: parent.height
                                Accessible.name: folded
                                    ? qsTr("Expand %1").arg(categoryLabel.text)
                                    : qsTr("Collapse %1").arg(categoryLabel.text)
                                onClicked: notebook.toggleRarity(listRow.modelData.tier)
                            }

                            Label {
                                id: categoryLabel
                                Layout.minimumWidth: 0
                                Layout.maximumWidth: Math.max(0, categoryHeading.width - notebook.rarityNameInset
                                    - rarityCount.implicitWidth - categoryHeading.spacing - 3)
                                text: rarityHeading.visible ? Frequency.label(listRow.modelData.tier) : ""
                                color: rarityHeading.visible ? Frequency.color(listRow.modelData.tier) : "#9898a2"
                                font.pixelSize: Typography.scaled(Typography.sectionLabelSize, backend.fontSizePercent, Window.window)
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            Label {
                                id: rarityCount
                                text: rarityHeading.visible ? qsTr("(%1)").arg(listRow.modelData.tierCount) : ""
                                color: "#9898a2"
                                font.pixelSize: Typography.scaled(Typography.sectionLabelSize, backend.fontSizePercent, Window.window)
                                Layout.rightMargin: 3
                            }

                            Item { Layout.fillWidth: true }
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.leftMargin: categoryLabel.x
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 1
                            color: categoryLabel.color
                            opacity: 0.65
                        }
                    }

                    ItemDelegate {
                        ClickCursor {}
                        id: wordItem
                        leftPadding: notebook.sortByRarity ? notebook.rarityNameInset : padding
                        visible: !notebook.sortByRarity || !notebook.foldedRarity[listRow.modelData.tier]
                        width: parent.width
                        height: Math.max(listRow.ListView.view.resultHeight, implicitHeight)
                        text: listRow.modelData.word
                        readonly property bool isGold: notebook.sentenceCounts.get(listRow.modelData.word)
                            >= notebook.goldThreshold
                        readonly property color headwordColor: isGold
                            ? (highlighted ? "#f7d77b" : "#c7a14e")
                            : (highlighted ? "#ffffff" : "#b8b8c4")
                        contentItem: Item {
                            implicitHeight: listContent.implicitHeight

                            Column {
                                id: listContent
                                width: parent.width
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 3

                                Label {
                                    id: listHeadword
                                    width: parent.width
                                    text: listRow.modelData.word
                                    color: wordItem.headwordColor
                                    font.pixelSize: Typography.scaled(notebook.listWordSize, backend.fontSizePercent, Window.window)
                                    font.weight: wordItem.highlighted ? Font.Medium : Font.Normal
                                    textFormat: Text.PlainText
                                    wrapMode: Text.Wrap
                                }

                                Label {
                                    width: parent.width
                                    visible: text.length > 0
                                    text: notebook.searchPreview(listRow.modelData.word)
                                    textFormat: Text.StyledText
                                    font.pixelSize: Typography.scaled(12, backend.fontSizePercent, Window.window)
                                    color: "#b8b8c4"
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 3
                                    elide: Text.ElideRight
                                }
                            }
                        }
                        highlighted: notebook.entry !== null && notebook.entry.word === listRow.modelData.word
                        onClicked: {
                            notebook.selectedWord = listRow.modelData.word
                            wordList.forceActiveFocus(Qt.MouseFocusReason)
                        }
                    }
                }
            }

            Rectangle {
                id: recordedStatus
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                readonly property int horizontalPadding: 12
                readonly property real verticalPadding: 9.6
                height: recordedContent.implicitHeight + 2 * verticalPadding
                radius: 5
                color: "#17171b"
                border.color: "#2a2a33"

                ColumnLayout {
                    id: recordedContent
                    anchors.fill: parent
                    anchors.leftMargin: recordedStatus.horizontalPadding
                    anchors.rightMargin: recordedStatus.horizontalPadding
                    anchors.topMargin: recordedStatus.verticalPadding
                    anchors.bottomMargin: recordedStatus.verticalPadding
                    spacing: 5

                    Repeater {
                        model: [
                            { filter: true, icon: "trophy", label: qsTr("Gold"), count: notebook.goldCount, color: "#f7d77b" },
                            { filter: false, icon: "wordbook", label: qsTr("Total"), count: notebook.savedEntries.length, color: "#ffffff" }
                        ]

                        AbstractButton {
                            id: recordedRow
                            required property var modelData
                            readonly property bool active: modelData.filter && notebook.goldOnly
                            readonly property color foreground: active ? "#17171b" : modelData.color
                            objectName: modelData.filter ? "goldCountFilter" : ""
                            Layout.fillWidth: true
                            implicitHeight: contentItem.implicitHeight + topPadding + bottomPadding
                            leftPadding: 4
                            rightPadding: 4
                            topPadding: 3
                            bottomPadding: 3
                            enabled: modelData.filter
                            hoverEnabled: enabled
                            checkable: modelData.filter
                            checked: active
                            text: modelData.label
                            Accessible.name: modelData.filter
                                ? qsTr("Show only golden words (%L1)").arg(modelData.count) : text
                            onClicked: notebook.goldOnly = checked

                            background: Rectangle {
                                radius: 3
                                color: recordedRow.active ? recordedRow.modelData.color
                                    : recordedRow.hovered ? "#24242a" : "transparent"
                                border.color: recordedRow.visualFocus ? recordedRow.foreground : "transparent"
                            }

                            contentItem: RowLayout {
                                spacing: 10

                                Image {
                                    source: "qrc:/icons/" + modelData.icon + ".svg"
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.preferredWidth: 16
                                    Layout.preferredHeight: 16
                                    fillMode: Image.PreserveAspectFit
                                    layer.enabled: recordedRow.active
                                    layer.effect: MultiEffect {
                                        colorization: 1
                                        colorizationColor: recordedRow.foreground
                                    }
                                }

                                Label {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    text: modelData.label
                                    color: recordedRow.foreground
                                    font.pixelSize: Typography.scaled(14.52, backend.fontSizePercent, Window.window)
                                    wrapMode: Text.Wrap
                                }

                                Label {
                                    text: qsTr("%L1").arg(modelData.count)
                                    font.family: lexiconCountDigitFamily
                                    color: recordedRow.foreground
                                    font.pixelSize: Typography.scaled(14.52, backend.fontSizePercent, Window.window)
                                    Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                                    horizontalAlignment: Text.AlignRight
                                }
                            }
                        }
                    }
                }
            }
        }

        WordCard {
            visible: notebook.entry !== null
            sentenceEditors: notebook.sentenceEditors
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.alignment: Qt.AlignTop
            entry: notebook.entry ?? null
            wordsBySentence: notebook.wordsBySentence
            linkTargets: notebook.linkTargets
            linkSignature: notebook.linkSignature
            highlightDefinition: notebook.searchPattern && notebook.searchDefinitions ? notebook.highlightedText : null
            highlightSentence: notebook.searchPattern && notebook.searchSentences ? notebook.highlightedText : null
            deleteColor: notebook.deleteColor
            onLookupRequested: (word) => notebook.lookupRequested(word)
            onDeleteRequested: (word) => notebook.confirmDelete(word)
            onWordLinkActivated: (word) => notebook.wordLinkActivated(word)
            onFamilyRequested: (family) => notebook.familyRequested(family)
            onStartFamilyRequested: (word) => notebook.startFamilyRequested(word)
        }
    }

    Flow {
        id: wordFormsStatus
        width: notebook.width
        spacing: 8
        visible: notebook.entry !== null && (backend.scanningWordForms || notebook.wordFormsFailures > 0)

        Label {
            text: backend.scanningWordForms
                ? qsTr("Finding word forms…")
                : qsTr("Could not check %n word(s).", "", notebook.wordFormsFailures)
            width: Math.min(implicitWidth, notebook.width)
            wrapMode: Text.Wrap
        }

        Button {
            ClickCursor {}
            text: qsTr("Retry word forms")
            visible: !backend.scanningWordForms
            onClicked: backend.retryWordForms()
        }
    }

    Dialog {
        id: deleteDialog
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(420, parent.width - 32)
        modal: true
        closePolicy: Popup.CloseOnEscape
        title: qsTr("Delete word")

        property string originalWord: ""
        property bool failed: false

        Binding {
            target: deleteDialog.header
            property: "color"
            value: notebook.deleteColor
        }

        function showFor(word) {
            originalWord = word
            failed = false
            open()
        }

        function submit() {
            if (backend.deleteNotebookWord(originalWord))
                close()
            else
                failed = true
        }

        onOpened: cancelWordAction.forceActiveFocus()

        contentItem: ColumnLayout {
            spacing: 8

            Label {
                Layout.fillWidth: true
                text: qsTr("Delete “%1” and all its saved meanings and sentences?").arg(deleteDialog.originalWord)
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
            }

            Label {
                Layout.fillWidth: true
                visible: deleteDialog.failed
                text: qsTr("Could not delete the word. Try again.")
                wrapMode: Text.Wrap
            }

            RowLayout {
                Layout.alignment: Qt.AlignRight

                Button {
                    ClickCursor {}
                    id: cancelWordAction
                    text: qsTr("Cancel")
                    flat: true
                    onClicked: deleteDialog.close()
                }

                Button {
                    ClickCursor {}
                    text: qsTr("Delete")
                    Material.foreground: notebook.deleteColor
                    onClicked: deleteDialog.submit()
                }
            }
        }
    }
}
