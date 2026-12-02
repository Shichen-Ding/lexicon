import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Typography.js" as Typography

Column {
    id: notebook
    spacing: 12

    readonly property bool dialogOpen: providerDialog.opened
    signal scrollRequested(real position)
    readonly property string deepSeekEndpoint: "https://api.deepseek.com/chat/completions"
    readonly property string deepSeekModel: "deepseek-flash"
    property var provider: backend.writingProvider()
    property string apiKey: ""
    property bool loadingApiKey: false
    property bool savingApiKey: false
    property string status: ""
    property string original: ""
    property string refinement: ""
    property string editorNotes: ""
    property bool refinementApplied: false
    property string refiningExerciseId: ""
    property string refiningSection: ""
    property bool generatingExercise: false
    property string submittingExerciseId: ""
    readonly property bool writingBusy: backend.refiningWriting || loadingApiKey || savingApiKey

    function restoreApiKey() {
        if (provider.endpoint) {
            loadingApiKey = true
            backend.loadWritingKey(provider.endpoint)
        }
    }

    Component.onCompleted: restoreApiKey()

    function modelReady() {
        if (writingBusy)
            return false
        if (!provider.endpoint || !provider.model
                || (provider.endpoint === deepSeekEndpoint && !apiKey.length)) {
            providerDialog.open()
            return false
        }
        return true
    }

    function requestRefinement() {
        if (!modelReady())
            return

        status = ""
        refinement = ""
        editorNotes = ""
        refinementApplied = false
        backend.refineWriting(freeDraft.text, provider.endpoint, provider.model, apiKey)
    }

    Connections {
        target: backend

        function onWritingKeyLoaded(endpoint, key) {
            if (endpoint === notebook.provider.endpoint) {
                notebook.apiKey = key
                notebook.loadingApiKey = false
            }
        }

        function onWritingKeySaved(endpoint) {
            if (endpoint === notebook.provider.endpoint)
                notebook.savingApiKey = false
        }

        function onWritingKeyStorageError(endpoint, message) {
            if (endpoint === notebook.provider.endpoint) {
                notebook.savingApiKey = false
                notebook.status = message
            }
        }

        function onWritingExerciseGenerated(exercise, error) {
            notebook.generatingExercise = false
            notebook.status = error
            if (!error)
                practice.openExercise(exercise.id)
        }

        function onWritingExerciseReviewed(id, review, error) {
            notebook.submittingExerciseId = ""
            practice.showEssayReview(id, review, error)
        }

        function onWritingRefined(input, output, notes, error) {
            if (notebook.refiningSection) {
                practice.setFeedback(notebook.refiningExerciseId, notebook.refiningSection, input, output, notes, error)
                notebook.refiningSection = ""
                notebook.refiningExerciseId = ""
                return
            }
            notebook.status = error
            if (!error) {
                notebook.original = input
                notebook.refinement = output
                notebook.editorNotes = notes
            }
        }
    }

    PageHeading {
        width: parent.width
        page: "notepad"
        title: qsTr("Notepad")
    }

    GridLayout {
        width: parent.width
        columns: width < 390 ? 1 : 2

        TabBar {
            id: notebookPage
            Layout.fillWidth: true

            TabButton {
                ClickCursor {}
                width: implicitWidth
                text: qsTr("Free writing")
                font.pixelSize: Typography.sectionLabelSize
            }

            TabButton {
                ClickCursor {}
                width: implicitWidth
                text: qsTr("Structured Writing")
                font.pixelSize: Typography.sectionLabelSize
            }
        }

        Button {
            ClickCursor {}
            text: qsTr("Model settings")
            enabled: !notebook.loadingApiKey && !notebook.savingApiKey
            flat: true
            onClicked: providerDialog.open()
        }
    }

    Label {
        width: parent.width
        visible: notebook.status.length > 0
        text: notebook.status
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: "#ff9ba0"
    }

    Column {
        id: freeWriting
        width: parent.width
        visible: notebookPage.currentIndex === 0
        spacing: 12

        Flow {
            width: parent.width
            spacing: 8

            Button {
                ClickCursor {}
                text: backend.refiningWriting && !notebook.refiningSection && !notebook.generatingExercise && !notebook.submittingExerciseId
                    ? qsTr("Refining…") : qsTr("Refine draft")
                enabled: freeDraft.text.trim().length > 0 && !notebook.writingBusy
                onClicked: notebook.requestRefinement()
            }

            Button {
                ClickCursor {}
                text: qsTr("View revision")
                visible: notebook.refinement.length > 0
                onClicked: notebook.scrollRequested(freeWriting.y + refinementSection.y)
            }
        }

        Label {
            width: parent.width
            text: qsTr("Refine draft sends your draft and Wordbook headwords to the configured model.")
            wrapMode: Text.Wrap
            opacity: 0.78
            font.pixelSize: 12
        }

        TextArea {
            id: freeDraft
            width: parent.width
            implicitHeight: Math.max(320, contentHeight + topPadding + bottomPadding)
            placeholderText: qsTr("Start writing…")
            Accessible.name: qsTr("Notepad draft")
            textFormat: TextEdit.PlainText
            wrapMode: TextEdit.Wrap
            selectByMouse: true

            property bool loaded: false
            Component.onCompleted: {
                text = backend.writingDraft()
                loaded = true
            }
            onTextChanged: {
                if (loaded)
                    backend.saveWritingDraft(text)
            }
        }

        WritingFeedback {
            id: refinementSection
            width: parent.width
            revision: notebook.refinement
            notes: notebook.editorNotes
            original: notebook.original
            draft: freeDraft.text
            applied: notebook.refinementApplied
            onApplyRequested: {
                freeDraft.text = notebook.refinement
                notebook.refinementApplied = true
            }
        }
    }

    StructuredExercise {
        id: practice
        width: parent.width
        visible: notebookPage.currentIndex === 1
        writingBusy: notebook.writingBusy
        generating: notebook.generatingExercise
        refiningSection: notebook.refiningSection
        refiningExerciseId: notebook.refiningExerciseId
        submittingExerciseId: notebook.submittingExerciseId
        onSubmissionRequested: (exerciseId) => {
            if (notebook.modelReady()) {
                notebook.status = ""
                notebook.submittingExerciseId = exerciseId
                backend.submitWritingExercise(exerciseId, notebook.provider.endpoint, notebook.provider.model, notebook.apiKey)
            }
        }
        onRequiredSectionRequested: (position) => notebook.scrollRequested(practice.y + position)
        onTopicRequested: {
            if (notebook.modelReady()) {
                notebook.status = ""
                notebook.generatingExercise = true
                backend.generateWritingExercise(notebook.provider.endpoint, notebook.provider.model, notebook.apiKey)
            }
        }
        onSectionRefinementRequested: (exerciseId, section, topic, question, text) => {
            if (notebook.modelReady()) {
                notebook.status = ""
                notebook.refiningExerciseId = exerciseId
                notebook.refiningSection = section
                backend.refineWriting(text, notebook.provider.endpoint, notebook.provider.model, notebook.apiKey,
                                      { topic, question })
            }
        }
    }

    Dialog {
        id: providerDialog
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(470, parent.width - 24)
        modal: true
        title: qsTr("Model settings")
        standardButtons: Dialog.Cancel | Dialog.Save

        onAboutToShow: {
            providerType.currentIndex = !notebook.provider.endpoint
                || notebook.provider.endpoint === notebook.deepSeekEndpoint ? 0 : 1
            endpoint.text = notebook.provider.endpoint
            model.text = notebook.provider.model
            key.text = notebook.apiKey
        }
        onAccepted: {
            const previousEndpoint = notebook.provider.endpoint
            const previousKey = notebook.apiKey
            backend.saveWritingProvider(
                providerType.currentIndex === 0 ? notebook.deepSeekEndpoint : endpoint.text,
                providerType.currentIndex === 0 ? notebook.deepSeekModel : model.text)
            notebook.provider = backend.writingProvider()
            notebook.apiKey = key.text.trim()
            key.clear()
            notebook.status = ""
            if (notebook.provider.endpoint
                    && (notebook.apiKey || (previousEndpoint === notebook.provider.endpoint && previousKey))) {
                notebook.savingApiKey = true
                backend.saveWritingKey(notebook.provider.endpoint, notebook.apiKey)
            } else if (previousEndpoint !== notebook.provider.endpoint) {
                notebook.restoreApiKey()
            }
        }
        onRejected: key.clear()

        contentItem: ColumnLayout {
            spacing: 8

            Label {
                Layout.fillWidth: true
                text: providerType.currentIndex === 0
                    ? qsTr("Enter your DeepSeek API key. Lexicon saves it in the system keyring.")
                    : qsTr("Enter the Chat Completions URL and model from your provider. Lexicon saves API keys in the system keyring.")
                wrapMode: Text.Wrap
            }

            ComboBox {
                ClickCursor {}
                id: providerType
                Layout.fillWidth: true
                model: [qsTr("DeepSeek"), qsTr("Custom provider")]
                Accessible.name: qsTr("Model provider")
                onActivated: key.clear()
            }

            TextField {
                id: endpoint
                Layout.fillWidth: true
                visible: providerType.currentIndex === 1
                placeholderText: qsTr("Endpoint URL, ending in /chat/completions")
                Accessible.name: qsTr("Model endpoint URL")
                inputMethodHints: Qt.ImhUrlCharactersOnly
                onTextEdited: {
                    if (text.trim() !== notebook.provider.endpoint && key.text === notebook.apiKey)
                        key.clear()
                }
            }

            TextField {
                id: model
                Layout.fillWidth: true
                visible: providerType.currentIndex === 1
                placeholderText: qsTr("Model name")
                Accessible.name: placeholderText
            }

            TextField {
                id: key
                Layout.fillWidth: true
                echoMode: TextInput.Password
                placeholderText: providerType.currentIndex === 0
                    ? qsTr("DeepSeek API key") : qsTr("API key (if required)")
                Accessible.name: placeholderText
            }
        }
    }


}
