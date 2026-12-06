import QtQuick
import QtQuick.Controls
import "Typography.js" as Typography

Column {
    id: notebook
    spacing: 12

    required property ModelSettings modelSettings
    signal scrollRequested(real position)
    property bool refiningDraft: false
    property string status: ""
    property string original: ""
    property string refinement: ""
    property string editorNotes: ""
    property bool refinementApplied: false
    property string refiningExerciseId: ""
    property string refiningSection: ""
    property bool generatingExercise: false
    property string submittingExerciseId: ""
    readonly property bool writingBusy: modelSettings.busy

    function requestRefinement() {
        if (!modelSettings.modelReady())
            return

        status = ""
        refinement = ""
        editorNotes = ""
        refinementApplied = false
        refiningDraft = true
        backend.refineWriting(freeDraft.text, modelSettings.provider.endpoint, modelSettings.provider.model, modelSettings.apiKey)
    }

    Connections {
        target: backend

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
            notebook.refiningDraft = false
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

    TabBar {
        id: notebookPage
        width: parent.width

        TabButton {
            ClickCursor {}
            width: implicitWidth
            text: qsTr("Free writing")
            font.pixelSize: Typography.scaled(Typography.sectionLabelSize, backend.fontSizePercent, Window.window)
        }

        TabButton {
            ClickCursor {}
            width: implicitWidth
            text: qsTr("Structured Writing")
            font.pixelSize: Typography.scaled(Typography.sectionLabelSize, backend.fontSizePercent, Window.window)
        }

        TabButton {
            ClickCursor {}
            width: implicitWidth
            text: qsTr("Activity Calendar")
            font.pixelSize: Typography.scaled(Typography.sectionLabelSize, backend.fontSizePercent, Window.window)
        }
    }

    Label {
        width: parent.width
        visible: notebookPage.currentIndex !== 2 && notebook.status.length > 0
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
                text: notebook.refiningDraft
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
            font.pixelSize: Typography.scaled(12, backend.fontSizePercent, Window.window)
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

    ActivityCalendar {
        width: parent.width
        visible: notebookPage.currentIndex === 2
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
            if (notebook.modelSettings.modelReady()) {
                notebook.status = ""
                notebook.submittingExerciseId = exerciseId
                backend.submitWritingExercise(exerciseId, notebook.modelSettings.provider.endpoint, notebook.modelSettings.provider.model, notebook.modelSettings.apiKey)
            }
        }
        onRequiredSectionRequested: (position) => notebook.scrollRequested(practice.y + position)
        onTopicRequested: {
            if (notebook.modelSettings.modelReady()) {
                notebook.status = ""
                notebook.generatingExercise = true
                backend.generateWritingExercise(notebook.modelSettings.provider.endpoint, notebook.modelSettings.provider.model, notebook.modelSettings.apiKey)
            }
        }
        onSectionRefinementRequested: (exerciseId, section, topic, question, text) => {
            if (notebook.modelSettings.modelReady()) {
                notebook.status = ""
                notebook.refiningExerciseId = exerciseId
                notebook.refiningSection = section
                backend.refineWriting(text, notebook.modelSettings.provider.endpoint, notebook.modelSettings.provider.model, notebook.modelSettings.apiKey,
                                      { topic, question })
            }
        }
    }
}
