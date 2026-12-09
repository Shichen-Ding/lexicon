import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "Typography.js" as Typography

ApplicationWindow {
    id: win
    width: 820
    height: 680
    minimumWidth: 340
    minimumHeight: 300
    visible: true
    title: "Lexicon"
    color: "#0e0e10"

    Material.theme: Material.Dark
    Material.accent: win.accentColor
    Material.background: "#17171b"
    Material.foreground: "#e9e9ec"
    Material.roundedScale: theme.radius

    readonly property real responsiveFontScale: Typography.windowFontScale(width, height)
    readonly property int navigationRailWidth: 60
    readonly property bool compact: width - navigationRailWidth < 560
    readonly property bool shortWindow: height < 460
    readonly property int navigationButtonSize: shortWindow ? 44 : 48
    readonly property int navigationIconSize: 32
    readonly property int settingsIconSize: 24
    readonly property int pageMargin: compact ? 16 : 28
    readonly property int headerMargin: shortWindow ? 6 : 15
    readonly property int mastheadHeight: shortWindow ? 30 : 36
    readonly property int pageGap: shortWindow ? 9 : 12
    readonly property int headingSearchGap: shortWindow ? 6 : 16
    readonly property int pageTop: headerMargin + mastheadHeight + pageGap

    property string currentPage: "dictionary"
    property bool sentenceMode: false
    property bool analyzingSentence: false
    property string submittedSentence: ""
    property string requestedSentence: ""
    property var sentenceTerms: []
    property bool hasSentenceAnalysis: false
    property var sentenceLookup: null
    property string definitionSourceChoice: ""
    readonly property bool hasSentenceContext: sentenceLookup?.term === backend.word
    readonly property string contextualDefinition: hasSentenceContext
        ? sentenceLookup.meaning : backend.savedContextDefinition
    readonly property bool aiDefinitionAvailable: !!contextualDefinition
        && (hasSentenceContext ? search.field.text.trim() === sentenceLookup.sentence.trim()
                               : backend.status !== "idle")
    readonly property string sentenceFallback: aiDefinitionAvailable
        && (definitionSourceChoice === "ai"
            || (definitionSourceChoice === "" && backend.status === "missing"))
        ? contextualDefinition : ""
    property string sentenceError: ""
    readonly property bool recentPage: currentPage === "dictionary" && !sentenceMode && backend.status === "idle"
    readonly property bool usesPanelScrolling: currentPage === "wordbook" || recentPage
    readonly property bool rememberSentenceFallback: !!sentenceFallback && hasSentenceContext
        && backend.status === "missing"
    onRememberSentenceFallbackChanged: {
        if (rememberSentenceFallback)
            backend.rememberContextDefinition(backend.word, sentenceFallback)
    }
    property color accentColor: theme.accent
    property color textPrimary: "#e9e9ec"
    property color textSecondary: "#9898a2"
    property color surfaceColor: "#17171b"
    property color lineColor: "#2a2a33"
    readonly property bool typing: activeFocusItem instanceof TextInput
                                   || activeFocusItem instanceof TextEdit
    readonly property int textAlign: Qt.application.layoutDirection === Qt.RightToLeft ? Text.AlignRight : Text.AlignLeft

    QtObject {
        id: sharedSentenceEditors
        property Item activeAddition: null
    }

    Binding {
        target: theme
        property: "accentOverride"
        value: backend.accentOverride
    }

    Binding {
        target: win
        property: "font.pointSize"
        when: backend.fontSizePercent !== 100 || win.responsiveFontScale < 1
        value: (Qt.application.font.pointSize > 0 ? Qt.application.font.pointSize : 10)
            * backend.fontSizePercent / 100 * win.responsiveFontScale
    }

    Timer {
        interval: 2500
        running: true
        onTriggered: backend.checkForUpdates(false)
    }

    Timer {
        interval: 60 * 60 * 1000
        running: true
        repeat: true
        onTriggered: backend.checkForUpdates(false)
    }

    Connections {
        target: backend
        function onUpdateAvailable(version, releaseUrl) {
            updateCard.version = version
            updateCard.releaseUrl = releaseUrl
            updateCard.open()
        }
    }

    Dialog {
        id: updateCard
        objectName: "updateCard"
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(405, parent.width - 24)
        modal: true
        closePolicy: backend.installingUpdate ? Popup.NoAutoClose : Popup.CloseOnEscape
        title: qsTr("Lexicon update available")
        property string version: ""
        property string releaseUrl: ""
        onOpened: useUpdateMirror.checked = backend.preferUpdateMirror

        ColumnLayout {
            width: parent.width

            Label {
                Layout.fillWidth: true
                text: qsTr("Lexicon %1 is available. You're using %2.")
                    .arg(Typography.emphasizedNumber(lexiconCountDigitFamily, updateCard.version))
                    .arg(Typography.emphasizedNumber(lexiconCountDigitFamily, Qt.application.version))
                textFormat: Text.StyledText
                wrapMode: Text.Wrap
            }

            CheckBox {
                id: useUpdateMirror
                Layout.fillWidth: true
                visible: backend.canInstallUpdate
                enabled: !backend.installingUpdate && !backend.checkingForUpdates
                text: qsTr("Download via GH-Proxy")
                ClickCursor {}
            }

            Label {
                Layout.fillWidth: true
                text: backend.updateStatus
                visible: text.length > 0 && text !== qsTr("Lexicon %1 is available.").arg(updateCard.version)
                wrapMode: Text.Wrap
            }

            UpdateProgress {
                Layout.fillWidth: true
            }
        }

        footer: DialogButtonBox {
            Button {
                ClickCursor {}
                text: qsTr("Later")
                enabled: !backend.installingUpdate
                onClicked: updateCard.close()
            }

            Button {
                ClickCursor {}
                text: backend.canInstallUpdate ? qsTr("Update and restart") : qsTr("View download")
                enabled: !backend.installingUpdate && !backend.checkingForUpdates
                onClicked: {
                    if (backend.canInstallUpdate)
                        backend.installUpdate(false, useUpdateMirror.checked)
                    else if (Qt.openUrlExternally(updateCard.releaseUrl))
                        updateCard.close()
                }
            }
        }
    }

    Dialog {
        id: whatsNewDialog
        objectName: "whatsNewDialog"
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(540, parent.width - 24)
        height: Math.min(420, parent.height - 24)
        modal: true
        title: qsTr("What’s new in Lexicon %1").arg(Typography.emphasizedNumber(lexiconCountDigitFamily, Qt.application.version))
        standardButtons: Dialog.Close
        onClosed: backend.dismissWhatsNew()

        contentItem: ScrollView {
            contentWidth: availableWidth
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

            Text {
                width: parent.width
                text: backend.whatsNew
                textFormat: Text.MarkdownText
                color: win.textPrimary
                wrapMode: Text.Wrap
            }
        }
    }

    Drawer {
        id: linkedWordDrawer
        objectName: "linkedWordDrawer"
        parent: Overlay.overlay
        edge: Qt.RightEdge
        dragMargin: 0
        width: Math.min(460, parent.width - 28)
        height: parent.height
        modal: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        padding: 20
        property string word: ""
        readonly property var entry: notebook.savedEntries.find(item => item.word === word)

        function showWord(target) {
            word = target
            if (entry && !visible)
                open()
        }

        onEntryChanged: {
            if (!entry && visible)
                close()
        }

        contentItem: ColumnLayout {
            spacing: 6

            ToolButton {
                Layout.alignment: Qt.AlignRight
                icon.source: "qrc:/icons/clear.svg"
                Accessible.name: qsTr("Close word card")
                ClickCursor {}
                onClicked: linkedWordDrawer.close()
            }

            WordCard {
                sentenceEditors: sharedSentenceEditors
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: 4
                entry: linkedWordDrawer.entry ?? null
                wordsBySentence: notebook.wordsBySentence
                linkTargets: notebook.linkTargets
                linkSignature: notebook.linkSignature
                onWordLinkActivated: (word) => linkedWordDrawer.showWord(word)
                onDeleteRequested: (word) => notebook.confirmDelete(word)
                onFamilyRequested: (family) => win.openWordFamily(family)
                onStartFamilyRequested: (word) => win.startWordFamily(word)
                onLookupRequested: (word) => {
                    linkedWordDrawer.close()
                    win.lookup(word)
                }
            }
        }
    }

    function openWordFamily(family) {
        linkedWordDrawer.close()
        currentPage = "wordmap"
        wordMap.openFamily(family)
    }

    function startWordFamily(word) {
        linkedWordDrawer.close()
        currentPage = "wordmap"
        wordMap.startFamily(word)
    }

    function setSentenceMode(active) {
        sentenceMode = active
        backend.clearSuggestions()
        scroll.contentItem.contentY = 0
        if (active) {
            sentenceInput.text = search.field.text
            sentenceInput.forceActiveFocus()
        } else {
            search.setText(sentenceInput.text)
            search.focusField()
        }
    }

    function showSentenceStart() {
        if (!sentenceMode || sentenceInput.text !== submittedSentence)
            return
        sentenceInput.cursorPosition = 0
        sentenceField.contentItem.contentY = 0
    }

    function analyzeSentence(regenerate) {
        if (analyzingSentence || !sentenceInput.text.trim())
            return
        requestedSentence = sentenceInput.text
        if (!regenerate && backend.restoreSentenceAnalysis(requestedSentence)) {
            scroll.contentItem.contentY = 0
            return
        }
        const provider = notebook.modelSettings
        if (!provider.modelReady())
            return
        analyzingSentence = true
        sentenceError = ""
        scroll.contentItem.contentY = 0
        backend.analyzeSentence(requestedSentence, provider.provider.endpoint,
                                provider.provider.model, provider.apiKey, regenerate)
    }

    Connections {
        target: backend
        function onSentenceAnalyzed(items, error) {
            win.analyzingSentence = false
            if (!error) {
                win.submittedSentence = win.requestedSentence
                win.sentenceTerms = items
                win.hasSentenceAnalysis = true
            }
            win.sentenceError = error
            Qt.callLater(win.showSentenceStart)
        }
    }

    function lookup(word, source, contextMeaning) {
        word = (word || "").trim()
        if (word.length === 0)
            return
        definitionSourceChoice = ""
        sentenceLookup = contextMeaning
            ? { term: word, meaning: contextMeaning, sentence: submittedSentence, draft: sentenceInput.text } : null
        currentPage = "dictionary"
        sentenceMode = false
        search.setText(contextMeaning ? submittedSentence : word)
        backend.search(word, source || "", contextMeaning || "", contextMeaning ? submittedSentence : "")
    }

    function dismissNavigationTooltip() {
        navigationTooltip.suppress()
    }

    onActiveChanged: if (!active) dismissNavigationTooltip()

    function dismissToolbarFocus(position) {
        if (currentPage === "dictionary" && sentenceMode) {
            if (sentenceInput.activeFocus && !sentenceField.contains(sentenceField.mapFromItem(null, position)))
                sentenceInput.focus = false
        } else if (currentPage === "dictionary")
            search.releaseFocusAt(null, position)
        else if (currentPage === "wordbook")
            notebook.releaseToolbarFocusAt(null, position)
    }

    function focusSearch() {
        currentPage = "dictionary"
        if (sentenceMode)
            sentenceInput.forceActiveFocus()
        else
            search.focusField()
    }

    function selectDictionarySource(source) {
        definitionSourceChoice = "dictionary"
        backend.source = source
    }

    function chooseSource(index) {
        const list = backend.sources
        if (index >= 0 && index < list.length && backend.enabledSources.some(source => source.id === list[index].id))
            selectDictionarySource(list[index].id)
    }

    Repeater {
        model: [
            { action: "focusSearch", run: () => win.focusSearch() },
            { action: "retry", run: () => backend.retry() },
            { action: "previousSuggestion", wordNavigation: true, run: () => notebook.stepWord(-1) },
            { action: "nextSuggestion", wordNavigation: true, run: () => notebook.stepWord(1) },
            { action: "shortcuts", run: () => notebook.openSettings(2) },
            { action: "quit", run: () => Qt.quit() },
            { action: "dictionary1", run: () => win.chooseSource(0) },
            { action: "dictionary2", run: () => win.chooseSource(1) },
            { action: "dictionary3", run: () => win.chooseSource(2) },
            { action: "dictionary4", run: () => win.chooseSource(3) }
        ]

        delegate: Item {
            required property var modelData

            Shortcut {
                sequences: {
                    const keys = backend.shortcuts[modelData.action]
                    return win.typing ? Array.from(keys).filter(key => /^(Ctrl|Alt|Meta)\+|^F\d+$/.test(key)) : keys
                }
                enabled: !notebook.settingsOpen && !linkedWordDrawer.visible
                    && (modelData.action !== "retry" || backend.status === "error")
                    && (!modelData.wordNavigation || (win.currentPage === "wordbook" && !win.typing
                        && notebook.wordNavigationAvailable && win.activeFocusItem?.parent !== railItems))
                onActivated: modelData.run()
            }
        }
    }

    onCurrentPageChanged: {
        backend.clearSuggestions()
        scroll.contentItem.contentY = 0
        if (currentPage === "wordbook")
            notebook.forceActiveFocus()
    }

    Item {
        anchors.fill: parent
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true

        Rectangle {
            id: navigationRail
            objectName: "navigationRail"
            width: win.navigationRailWidth
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            color: win.surfaceColor

            Rectangle {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: 1
                color: win.lineColor
            }

            readonly property bool motionEnabled: backend.animationsEnabled
                && (Application.styleHints.accessibility?.motionPreference ?? 0) !== (Qt.MotionPreference?.ReducedMotion ?? 1)

            component RailBackground: Rectangle {
                id: fill
                required property bool motionEnabled
                required property bool pressed
                required property bool hoverActive
                required property color ink
                property color selectionInk: "transparent"
                property bool selected: false
                property real selectionOpacity: selected ? 1 : 0
                property real interactionOpacity: pressed ? 1 : hoverActive ? 0.75 : 0

                radius: height / 2
                transformOrigin: Item.Center
                color: Qt.tint(
                    Qt.rgba(selectionInk.r, selectionInk.g, selectionInk.b, selectionInk.a * selectionOpacity),
                    Qt.rgba(ink.r, ink.g, ink.b, ink.a * interactionOpacity))

                onSelectedChanged: if (selected && motionEnabled) {
                    if (selectionOpacity === 0)
                        scale = 0.94
                    grow.start()
                }

                onMotionEnabledChanged: if (!motionEnabled) {
                    grow.stop()
                    scale = 1
                    selectionFade.complete()
                    hoverFade.complete()
                }

                Behavior on selectionOpacity {
                    enabled: fill.motionEnabled
                    NumberAnimation { id: selectionFade; duration: 165; easing.type: Easing.OutCubic }
                }

                Behavior on interactionOpacity {
                    enabled: fill.motionEnabled
                    NumberAnimation { id: hoverFade; duration: 120; easing.type: Easing.OutCubic }
                }

                NumberAnimation on scale {
                    id: grow
                    running: false
                    to: 1
                    duration: 165
                    easing.type: Easing.OutCubic
                }
            }

            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: win.headerMargin + (win.mastheadHeight - win.navigationButtonSize) / 2
                width: railItems.width
                height: railItems.height

                Column {
                    id: railItems
                    spacing: 4

                    function step(index, offset) {
                        const button = railPages.itemAt(index + offset)
                        if (button) {
                            win.currentPage = button.modelData.page
                            button.forceActiveFocus(Qt.TabFocusReason)
                        }
                    }

                    Repeater {
                        id: railPages
                        model: [
                            { page: "dictionary", label: qsTr("Dictionary") },
                            { page: "wordbook", label: qsTr("Wordbook") },
                            { page: "wordmap", label: qsTr("Wordmap") },
                            { page: "notepad", label: qsTr("Notepad") },
                            { page: "calendar", label: qsTr("Activity Calendar") }
                        ]

                        Button {
                            id: railButton
                            required property var modelData
                            required property int index
                            readonly property bool selected: win.currentPage === modelData.page
                            readonly property color idleColor: theme.tintedGray("#b8b8c4", theme.accent)

                            ClickCursor {}
                            width: win.navigationButtonSize
                            height: win.navigationButtonSize
                            padding: 6
                            text: modelData.label
                            display: AbstractButton.IconOnly
                            hoverEnabled: true
                            flat: true
                            background: RailBackground {
                                motionEnabled: navigationRail.motionEnabled
                                pressed: railButton.down
                                hoverActive: railButton.hovered || railButton.visualFocus
                                ink: railButton.Material.rippleColor
                                selected: railButton.selected
                                selectionInk: win.Material.listHighlightColor
                            }
                            icon.source: "qrc:/icons/" + modelData.page + ".svg"
                            icon.color: selected ? win.accentColor : idleColor
                            Behavior on icon.color {
                                enabled: navigationRail.motionEnabled
                                ColorAnimation { duration: 165; easing.type: Easing.OutCubic }
                            }
                            icon.width: win.navigationIconSize
                            icon.height: win.navigationIconSize
                            Accessible.name: modelData.label
                            Accessible.selected: selected
                            Keys.onUpPressed: railItems.step(index, -1)
                            Keys.onDownPressed: railItems.step(index, 1)
                            Keys.onReturnPressed: clicked()

                            HoverHandler {
                                acceptedDevices: PointerDevice.Mouse
                                onHoveredChanged: {
                                    if (hovered && win.active)
                                        navigationTooltip.begin(railButton, railButton.text)
                                    else
                                        navigationTooltip.leave(railButton)
                                }
                            }
                            onClicked: {
                                navigationTooltip.suppress()
                                if (modelData.page === "dictionary")
                                    win.focusSearch()
                                else
                                    win.currentPage = modelData.page
                            }
                        }
                    }
                }

            }

            ToolButton {
                id: railSettings
                ClickCursor {}
                objectName: "settingsButton"
                background: RailBackground {
                    motionEnabled: navigationRail.motionEnabled
                    pressed: railSettings.down
                    hoverActive: railSettings.hovered || railSettings.visualFocus
                    ink: railSettings.Material.rippleColor
                }
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 8
                width: 40
                height: 40
                display: AbstractButton.IconOnly
                icon.source: "qrc:/icons/settings.svg"
                icon.color: theme.tintedGray("#b8b8c4", theme.accent)
                icon.width: win.settingsIconSize
                icon.height: win.settingsIconSize
                Accessible.name: qsTr("Settings")
                hoverEnabled: true
                HoverHandler {
                    acceptedDevices: PointerDevice.Mouse
                    onHoveredChanged: {
                        if (hovered && win.active)
                            navigationTooltip.begin(railSettings, railSettings.Accessible.name)
                        else
                            navigationTooltip.leave(railSettings)
                    }
                }
                onClicked: {
                    navigationTooltip.suppress()
                    notebook.openSettings()
                }
            }
        }

        SidebarTooltip {
            id: navigationTooltip
            parent: win.contentItem
            rail: navigationRail
        }

        ColumnLayout {
            anchors.left: navigationRail.right
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            spacing: 0

            Item {
                Layout.fillWidth: true
                Layout.topMargin: win.headerMargin
                implicitHeight: win.mastheadHeight

                Item {
                    width: Math.min(parent.width - 2 * win.pageMargin, 720)
                    height: parent.height
                    anchors.horizontalCenter: parent.horizontalCenter

                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: -6
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 9

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "LEXICON"
                            color: win.textSecondary
                            font.pixelSize: Typography.scaled(13, backend.fontSizePercent, Window.window)
                            font.weight: Font.DemiBold
                            font.letterSpacing: 2.6
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Qt.application.version
                            font.family: lexiconCountDigitFamily
                            color: win.textSecondary
                            font.pixelSize: Typography.scaled(11, backend.fontSizePercent, Window.window)
                        }
                    }
                }
            }

            Item {
                visible: win.currentPage === "dictionary"
                Layout.fillWidth: true
                Layout.topMargin: win.pageGap
                Layout.bottomMargin: 4
                implicitHeight: header.implicitHeight
                // The suggestion list hangs below the search bar and must paint
                // over the results, which are a sibling of this header.
                z: 5

                Column {
                    id: header
                    width: Math.min(parent.width - 2 * win.pageMargin, 720)
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: win.headingSearchGap

                    PageHeading {
                        width: parent.width
                        visible: win.currentPage === "dictionary"
                        page: "dictionary"
                        title: qsTr("Dictionary")
                    }

                    RowLayout {
                        id: dictionarySearchRow
                        // The suggestions extend below this row and cover the source buttons.
                        z: 1
                        width: parent.width
                        spacing: 8

                        SearchBar {
                            id: search
                            Layout.fillWidth: true
                            z: 10
                            visible: !win.sentenceMode
                            compact: win.compact
                            maximumSuggestionsHeight: win.height - win.pageTop - dictionarySearchRow.y - y - height - 12
                            foreground: win.textPrimary
                            hint: win.textSecondary
                            surface: win.surfaceColor
                            line: win.lineColor
                            onSearchRequested: (word) => win.lookup(word)
                            onSearchCleared: {
                                win.sentenceLookup = null
                                backend.search("")
                                scroll.contentItem.contentY = 0
                            }
                        }

                        ScrollView {
                            id: sentenceField
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.min(search.implicitHeight + 2 * sentenceFontMetrics.lineSpacing,
                                Math.max(search.implicitHeight, sentenceInput.contentHeight
                                    + sentenceInput.topPadding + sentenceInput.bottomPadding))
                            visible: win.sentenceMode
                            clip: true
                            contentWidth: availableWidth
                            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                            background: Rectangle {
                                color: win.surfaceColor
                                radius: Math.min(12, theme.radius)
                                border.color: sentenceInput.activeFocus ? win.accentColor : win.lineColor

                                Label {
                                    anchors.left: parent.left
                                    anchors.leftMargin: sentenceInput.leftPadding
                                    anchors.top: parent.top
                                    anchors.topMargin: sentenceInput.topPadding
                                    visible: sentenceInput.length === 0 && sentenceInput.preeditText.length === 0
                                    text: sentenceInput.placeholderText
                                    color: win.textSecondary
                                    font: sentenceInput.font
                                }
                            }

                            TextArea {
                                id: sentenceInput
                                objectName: "aiSentenceInput"
                                FontMetrics {
                                    id: sentenceFontMetrics
                                    font: search.field.font
                                }
                                placeholderText: qsTr("Paste a sentence and press Enter")
                                Accessible.name: qsTr("Sentence to analyze")
                                background: null
                                topInset: 0
                                topPadding: Math.max(0, (search.implicitHeight - sentenceFontMetrics.height) / 2)
                                bottomPadding: topPadding
                                leftPadding: copySentenceInput.x + copySentenceInput.width + 9
                                rightPadding: clearSentenceInput.visible ? clearSentenceInput.width + 10 : 16
                                font: search.field.font
                                wrapMode: TextEdit.Wrap

                                Keys.onPressed: (event) => {
                                    const modified = event.modifiers & (Qt.ShiftModifier | Qt.ControlModifier
                                        | Qt.AltModifier | Qt.MetaModifier)
                                    if (!modified && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
                                        event.accepted = true
                                        win.analyzeSentence(false)
                                    }
                                }
                            }
                        }

                        ToolButton {
                            id: copySentenceInput
                            objectName: "copyAiSentenceButton"
                            parent: sentenceField
                            anchors.left: parent.left
                            anchors.leftMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            z: 1
                            width: 32
                            height: 32
                            visible: sentenceField.visible
                            enabled: sentenceInput.length > 0
                            focusPolicy: Qt.TabFocus
                            display: AbstractButton.IconOnly
                            icon.source: "qrc:/icons/copy.svg"
                            icon.width: 16
                            icon.height: 16
                            Accessible.name: qsTr("Copy sentence")
                            ClickCursor {}
                            HoverTip {
                                text: parent.Accessible.name
                                visible: parent.hovered
                            }
                            onClicked: backend.copySentence(sentenceInput.text)
                        }

                        ToolButton {
                            id: clearSentenceInput
                            objectName: "clearAiSearchButton"
                            parent: sentenceField
                            anchors.right: parent.right
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            z: 1
                            width: 32
                            height: 32
                            visible: sentenceField.visible && sentenceInput.length > 0
                            focusPolicy: Qt.TabFocus
                            display: AbstractButton.IconOnly
                            icon.source: "qrc:/icons/clear.svg"
                            icon.width: 16
                            icon.height: 16
                            Accessible.name: qsTr("Clear AI search")
                            ClickCursor {}
                            HoverTip {
                                text: parent.Accessible.name
                                visible: parent.hovered
                            }
                            onClicked: {
                                sentenceInput.clear()
                                sentenceInput.forceActiveFocus()
                            }
                        }

                        ToolButton {
                            id: sentenceToggle
                            ClickCursor {}
                            Layout.alignment: Qt.AlignTop
                            checkable: true
                            checked: win.sentenceMode
                            icon.source: checked ? "qrc:/icons/sparkle-filled.svg" : "qrc:/icons/sparkle.svg"
                            icon.color: checked ? win.accentColor : win.textSecondary
                            icon.width: 21
                            icon.height: 21
                            Accessible.name: qsTr("AI sentence search")
                            HoverTip {
                                text: parent.Accessible.name
                                visible: parent.hovered
                            }
                            onClicked: {
                                win.setSentenceMode(checked)
                                if (checked)
                                    win.analyzeSentence(false)
                            }
                        }
                    }

                    Flow {
                        width: parent.width
                        spacing: 8
                        visible: win.sentenceMode && (win.analyzingSentence || win.hasSentenceAnalysis)

                        Label {
                            visible: win.analyzingSentence
                            text: qsTr("Analyzing…")
                            color: win.textSecondary
                        }

                        Button {
                            ClickCursor {}
                            text: qsTr("Regenerate")
                            visible: win.hasSentenceAnalysis
                            enabled: !win.analyzingSentence && !notebook.modelSettings.busy
                                && sentenceInput.text === win.submittedSentence
                            flat: true
                            onClicked: win.analyzeSentence(true)
                        }
                    }

                    SourceBar {
                        width: parent.width
                        showingAiDefinition: !!win.sentenceFallback
                        showAiBack: !!win.sentenceLookup && win.sentenceTerms.length > 0
                        onAiBackRequested: {
                            if (search.field.text === win.sentenceLookup.sentence)
                                search.setText(win.sentenceLookup.draft)
                            win.setSentenceMode(true)
                        }
                        aiDefinitionAvailable: win.aiDefinitionAvailable
                        showAiRegenerate: win.hasSentenceContext
                        aiRegenerateEnabled: !win.analyzingSentence && !notebook.modelSettings.busy
                            && !!search.field.text.trim()
                        onAiRegenerateRequested: {
                            win.setSentenceMode(true)
                            win.analyzeSentence(true)
                        }
                        onDictionarySelected: (source) => win.selectDictionarySource(source)
                        onAiDefinitionSelected: win.definitionSourceChoice = "ai"
                        visible: !win.sentenceMode
                        hint: win.textSecondary
                        line: win.lineColor
                    }

                }
            }

            ScrollView {
                id: scroll
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.topMargin: win.currentPage === "dictionary"
                    ? (win.shortWindow ? 8 : 20) : win.pageGap - 8
                clip: true
                contentWidth: availableWidth
                contentHeight: page.height
                Binding {
                    target: scroll.contentItem
                    property: "interactive"
                    when: win.usesPanelScrolling
                    value: false
                }
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                ScrollBar.vertical: ScrollBar {
                    id: pageScrollBar
                    orientation: Qt.Vertical
                    anchors.top: scroll.top
                    anchors.bottom: scroll.bottom
                    anchors.right: scroll.right
                    policy: win.usesPanelScrolling
                        ? ScrollBar.AlwaysOff : ScrollBar.AsNeeded
                    minimumSize: 0.07
                    implicitWidth: 16
                    padding: 3

                    background: Rectangle {
                        visible: pageScrollBar.size < 1
                        color: win.surfaceColor
                        radius: 4
                    }

                    contentItem: Rectangle {
                        visible: pageScrollBar.size < 1
                        color: pageScrollBar.pressed || pageScrollBar.hovered ? win.accentColor : win.textSecondary
                        radius: 5
                    }
                }

                Item {
                    id: page
                    width: scroll.availableWidth
                    height: win.usesPanelScrolling ? scroll.availableHeight
                        : (win.currentPage === "notepad" ? writingNotebook.height
                           : win.currentPage === "calendar" ? activityCalendar.height
                           : win.currentPage === "wordmap" ? wordMap.height
                           : win.sentenceMode ? analysisResults.height : contentColumn.height)
                          + (win.shortWindow ? 24 : 64)

                    NotebookView {
                        id: notebook
                        sentenceEditors: sharedSentenceEditors
                        headingSearchGap: Math.round(win.headingSearchGap * 1.2)
                        viewportHeight: Math.max(0, scroll.availableHeight - y - (win.shortWindow ? 18 : 26))
                        width: Math.min(760, page.width - 2 * win.pageMargin)
                        x: (page.width - width) / 2
                        y: 8
                        visible: win.currentPage === "wordbook"
                        onLookupRequested: (word) => win.lookup(word)
                        onWordLinkActivated: (word) => notebook.openWord(word)
                        onFamilyRequested: (family) => win.openWordFamily(family)
                        onStartFamilyRequested: (word) => win.startWordFamily(word)
                    }

                    WordMap {
                        id: wordMap
                        width: Math.min(720, page.width - 2 * win.pageMargin)
                        x: (page.width - width) / 2
                        y: 8
                        visible: win.currentPage === "wordmap"
                        entries: visible ? notebook.savedEntries : []
                        onWordRequested: (word) => {
                            win.currentPage = "wordbook"
                            notebook.openWord(word)
                        }
                    }

                    WritingNotebook {
                        id: writingNotebook
                        modelSettings: notebook.modelSettings
                        width: Math.min(720, page.width - 2 * win.pageMargin)
                        x: (page.width - width) / 2
                        y: 8
                        visible: win.currentPage === "notepad"
                        onScrollRequested: (position) => {
                            const flick = scroll.contentItem
                            flick.contentY = Math.min(writingNotebook.y + position, Math.max(0, page.height - flick.height))
                        }
                    }

                    ActivityCalendar {
                        id: activityCalendar
                        width: Math.min(760, page.width - 2 * win.pageMargin)
                        x: (page.width - width) / 2
                        y: 8
                        visible: win.currentPage === "calendar"
                    }

                    Column {
                        id: analysisResults
                        width: Math.min(720, page.width - 2 * win.pageMargin)
                        x: (page.width - width) / 2
                        y: 8
                        spacing: 8
                        visible: win.currentPage === "dictionary" && win.sentenceMode

                        Label {
                            width: parent.width
                            visible: text.length > 0
                            text: win.sentenceError || (win.hasSentenceAnalysis && !win.sentenceTerms.length
                                ? qsTr("No useful terms found.") : "")
                            color: win.sentenceError ? "#ff9ba0" : win.textSecondary
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                        }

                        Repeater {
                            model: win.sentenceTerms

                            ItemDelegate {
                                id: termRow
                                required property var modelData
                                width: analysisResults.width
                                Accessible.name: modelData.term
                                enabled: !win.analyzingSentence
                                ClickCursor {}
                                onClicked: win.lookup(modelData.term, "", modelData.meaning)

                                contentItem: Column {
                                    spacing: 4

                                    Label {
                                        width: parent.width
                                        text: termRow.modelData.term
                                        color: win.accentColor
                                        textFormat: Text.PlainText
                                        wrapMode: Text.Wrap
                                        font.weight: Font.DemiBold
                                    }

                                    Label {
                                        width: parent.width
                                        text: termRow.modelData.meaning
                                        color: win.textSecondary
                                        textFormat: Text.PlainText
                                        wrapMode: Text.Wrap
                                    }
                                }
                            }
                        }
                    }

                    Column {
                        id: contentColumn
                        transformOrigin: Item.TopLeft

                        WordTransition {
                            id: dictionaryTransition
                            surface: contentColumn
                            word: ""
                            readonly property string resultWord:
                                backend.status === "found" || backend.status === "missing" || win.sentenceFallback
                                    ? backend.word : ""

                            onResultWordChanged: Qt.callLater(syncResultWord)

                            function syncResultWord() {
                                dictionaryTransition.word = resultWord
                            }
                        }
                        width: Math.min(720, page.width - 2 * win.pageMargin)
                        x: (page.width - width) / 2
                        y: 8
                        spacing: 24
                        visible: win.currentPage === "dictionary" && !win.sentenceMode

                        Column {
                            width: parent.width
                            spacing: 18
                            visible: backend.status === "idle"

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
                                        font.pixelSize: Typography.scaled(Typography.sectionLabelSize, backend.fontSizePercent, Window.window)
                                        font.weight: Font.Medium
                                    }

                                    Text {
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: qsTr("Clear")
                                        color: clearMouse.containsMouse ? win.textPrimary : win.textSecondary
                                        font.pixelSize: Typography.scaled(12, backend.fontSizePercent, Window.window)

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

                                ScrollView {
                                    id: recentLookups
                                    width: parent.width
                                    height: Math.max(0, page.height - contentColumn.y - y - 10)
                                    contentWidth: availableWidth
                                    contentHeight: recentEntries.implicitHeight
                                    clip: true
                                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                                    ScrollBar.vertical.policy: ScrollBar.AlwaysOff

                                    Flow {
                                        id: recentEntries
                                        width: recentLookups.availableWidth
                                        spacing: 8

                                        Repeater {
                                            model: backend.history

                                            delegate: Rectangle {
                                                width: Math.min(parent.width, wordText.implicitWidth + 24)
                                                height: 30
                                                radius: Math.min(6, theme.radius)
                                                color: wordMouse.containsMouse ? "#202028" : win.surfaceColor
                                                border.width: 1
                                                border.color: win.lineColor

                                                Text {
                                                    id: wordText
                                                    width: parent.width - 24
                                                    anchors.centerIn: parent
                                                    elide: Text.ElideRight
                                                    textFormat: Text.PlainText
                                                    text: modelData
                                                    color: win.textSecondary
                                                    font.pixelSize: Typography.scaled(13, backend.fontSizePercent, Window.window)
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
                        }

                        Row {
                            width: parent.width
                            spacing: 12
                            visible: backend.status === "loading" && !win.sentenceFallback

                            BusyIndicator {
                                width: 22
                                height: 22
                                running: backend.status === "loading"
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: qsTr("Searching…")
                                color: win.textSecondary
                                font.pixelSize: Typography.scaled(15, backend.fontSizePercent, Window.window)
                            }
                        }

                        Column {
                            width: parent.width
                            spacing: 12
                            visible: backend.status === "missing" || !!win.sentenceFallback

                            Text {
                                width: parent.width
                                text: win.sentenceFallback ? backend.word
                                    : qsTr("No definitions found for “%1”.").arg(backend.word)
                                textFormat: Text.PlainText
                                color: win.textPrimary
                                font.pixelSize: Typography.scaled(22, backend.fontSizePercent, Window.window)
                                font.weight: Font.Medium
                                wrapMode: Text.Wrap
                                horizontalAlignment: win.textAlign
                            }

                            Column {
                                width: parent.width
                                visible: win.sentenceFallback.length > 0
                                spacing: 6

                                Text {
                                    width: parent.width
                                    text: qsTr("AI definition in context")
                                    color: win.accentColor
                                    font.pixelSize: Typography.scaled(13, backend.fontSizePercent, Window.window)
                                    font.weight: Font.Medium
                                    wrapMode: Text.Wrap
                                }

                                SentenceNotes {
                                    id: aiDefinitionNotes
                                    sentenceEditors: sharedSentenceEditors
                                    width: parent.width
                                    word: backend.word
                                    definition: win.sentenceFallback
                                    addBesideDefinition: true
                                    wordsBySentence: notebook.wordsBySentence
                                    linkTargets: notebook.linkTargets
                                    linkSignature: notebook.linkSignature
                                    onWordLinkActivated: (word) => linkedWordDrawer.showWord(word)
                                    sentences: backend.dictionarySenses.find(sense =>
                                        !sense.partOfSpeech && sense.definition === definition)?.sentences ?? []

                                    definitionContent: SelectableDefinition {
                                        markup: aiDefinitionNotes.linkedDefinition(aiDefinitionNotes.definition)
                                        color: win.textPrimary
                                        font.pixelSize: Typography.scaled(16, backend.fontSizePercent, Window.window)
                                        onLinkActivated: (link) => linkedWordDrawer.showWord(decodeURIComponent(link))
                                    }
                                }
                            }

                            Text {
                                width: parent.width
                                visible: backend.status === "missing" && !backend.spellingHint.length && (!win.sentenceFallback
                                    || backend.phraseMatches.length > 0 || backend.lookingForPhraseMatches)
                                text: backend.phraseMatches.length ? qsTr("Possible matches")
                                    : backend.lookingForPhraseMatches ? qsTr("Looking for possible matches…")
                                    : qsTr("Check the spelling, or try another source.")
                                color: win.textSecondary
                                font.pixelSize: Typography.scaled(15, backend.fontSizePercent, Window.window)
                                wrapMode: Text.Wrap
                                horizontalAlignment: win.textAlign
                            }

                            Text {
                                width: parent.width
                                visible: backend.status === "missing" && backend.spellingHint.length > 0
                                text: qsTr("Did you mean: %1").arg(
                                    '<a href="correction"><i>' + backend.spellingHint + '</i></a>')
                                textFormat: Text.StyledText
                                color: win.textSecondary
                                linkColor: win.accentColor
                                wrapMode: Text.Wrap
                                onLinkActivated: win.lookup(backend.spellingHint, backend.source)
                                HoverHandler {
                                    cursorShape: parent.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor
                                }
                            }

                            Repeater {
                                model: backend.status === "missing" ? backend.phraseMatches : []
                                delegate: ItemDelegate {
                                    ClickCursor {}
                                    id: phraseMatch
                                    required property string modelData
                                    width: parent.width
                                    text: modelData
                                    contentItem: Text {
                                        text: phraseMatch.text
                                        textFormat: Text.PlainText
                                        color: win.textPrimary
                                        font.pixelSize: Typography.scaled(16, backend.fontSizePercent, Window.window)
                                        wrapMode: Text.Wrap
                                    }
                                    onClicked: win.lookup(modelData, "wiktionary")
                                }
                            }
                        }

                        Rectangle {
                            width: parent.width
                            implicitHeight: errorColumn.implicitHeight + 40
                            visible: backend.status === "error" && !win.sentenceFallback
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
                                    font.pixelSize: Typography.scaled(15, backend.fontSizePercent, Window.window)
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
                                        font.pixelSize: Typography.scaled(13, backend.fontSizePercent, Window.window)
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
                            spacing: win.compact ? 18 : 30
                            visible: backend.status === "found" && !win.sentenceFallback

                            Column {
                                width: parent.width
                                spacing: 4
                                visible: backend.correctedFrom.length > 0

                                Text {
                                    width: parent.width
                                    text: qsTr("These are results for %1").arg('<i>' + (backend.correctedFrom.length ? backend.word : '') + '</i>')
                                    textFormat: Text.StyledText
                                    color: win.textSecondary
                                    wrapMode: Text.Wrap
                                }

                                Text {
                                    width: parent.width
                                    text: qsTr("Search instead for %1").arg(
                                        '<a href="original">' + backend.correctedFrom + '</a>')
                                    textFormat: Text.StyledText
                                    color: win.textSecondary
                                    linkColor: win.accentColor
                                    wrapMode: Text.Wrap
                                    onLinkActivated: {
                                        search.setText(backend.correctedFrom)
                                        backend.searchOriginalSpelling()
                                    }
                                    HoverHandler {
                                        cursorShape: parent.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    }
                                }
                            }

                            ResultView {
                                id: dictionaryResult
                                sentenceEditors: sharedSentenceEditors
                                modelSettings: notebook.modelSettings
                                width: parent.width
                                compact: win.compact
                                word: backend.word
                                entries: backend.entries
                                contextMeaning: win.sentenceLookup?.term === backend.word
                                    ? win.sentenceLookup.meaning : ""
                                contextSentence: contextMeaning ? win.submittedSentence : ""
                                linkTargets: notebook.linkTargets
                                linkSignature: notebook.linkSignature
                                onWordLinkActivated: (word) => linkedWordDrawer.showWord(word)
                                foreground: win.textPrimary
                                hint: win.textSecondary
                                surface: win.surfaceColor
                                line: win.lineColor
                                onLookupRequested: (word) => win.lookup(word)
                            }

                            Button {
                                ClickCursor {}
                                flat: true
                                visible: dictionaryResult.canFocusDefinition
                                text: dictionaryResult.showAllDefinitions ? qsTr("Show closest definition")
                                    : qsTr("Show all definitions")
                                onClicked: dictionaryResult.showAllDefinitions = !dictionaryResult.showAllDefinitions
                            }

                            Text {
                                width: parent.width
                                text: qsTr("Definitions from %1").arg(backend.sourceName)
                                color: sourceMouse.containsMouse ? win.accentColor : win.textSecondary
                                font.pixelSize: Typography.scaled(13, backend.fontSizePercent, Window.window)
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

    }

    Component.onCompleted: {
        if (backend.whatsNew)
            Qt.callLater(() => whatsNewDialog.open())
        else
            search.focusField()
        backend.enableAutomaticWordForms()
    }
}
