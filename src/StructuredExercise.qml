import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Typography.js" as Typography

Column {
    id: practice
    spacing: 14

    required property bool writingBusy
    required property bool generating
    required property string refiningSection
    required property string refiningExerciseId
    required property string submittingExerciseId
    signal topicRequested()
    signal submissionRequested(string exerciseId)
    signal requiredSectionRequested(real position)
    signal sectionRefinementRequested(string exerciseId, string section, string topic, string question, string text)

    property var exercises: backend.writingExercises()
    property string selectedId: exercises.length ? exercises[0].id : ""
    readonly property var selectedExercise: exercises.find(exercise => exercise.id === selectedId)
    property var feedbackBySection: ({})
    property bool showRequired: false
    property bool exerciseSubmitted: false
    property string saveStatus: ""
    property string submissionError: ""
    property var essayReview: ({})
    readonly property bool submitting: submittingExerciseId.length > 0 && submittingExerciseId === selectedId

    onSelectedExerciseChanged: {
        showRequired = false
        saveStatus = ""
        submissionError = ""
        essayReview = selectedExercise?.review || {}
        exerciseSubmitted = !!essayReview.submitted
    }

    function saveDraft() {
        const title = backend.saveWritingExerciseDraft(selectedId)
        if (title) {
            openExercise(selectedId)
            saveStatus = qsTr("Draft saved as “%1”.").arg(title)
        } else {
            saveStatus = qsTr("Could not save the draft. Try again.")
        }
    }

    function submitExercise() {
        showRequired = true
        submissionError = ""
        for (let i = 0; i < sectionEditors.count; i++) {
            const section = sectionEditors.itemAt(i)
            if (section.missingRequiredAnswer) {
                section.focusAnswer()
                return
            }
        }

        showRequired = false
        submissionRequested(selectedId)
    }

    function showEssayReview(id, review, error) {
        if (id !== selectedId)
            return
        submissionError = error
        if (!error) {
            essayReview = review
            exerciseSubmitted = review.submitted
        }
    }

    function openExercise(id) {
        exercises = backend.writingExercises()
        selectedId = id
    }

    function setFeedback(exerciseId, section, original, revision, notes, error) {
        const updated = Object.assign({}, feedbackBySection)
        updated[exerciseId + "/" + section] = { original, revision, notes, error, applied: false }
        feedbackBySection = updated
    }

    Label {
        text: qsTr("Exercise")
        font.pixelSize: Typography.scaled(20, backend.fontSizePercent, Window.window)
        font.weight: Font.DemiBold
    }

    RowLayout {
        width: practice.width

        ComboBox {
            ClickCursor {}
            id: exercisePicker
            visible: practice.exercises.length > 0
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            model: practice.exercises
            textRole: "title"
            valueRole: "id"
            currentIndex: practice.exercises.findIndex(exercise => exercise.id === practice.selectedId)
            Accessible.name: qsTr("Saved exercises")
            onActivated: practice.openExercise(currentValue)
        }

        Button {
            ClickCursor {}
            text: practice.generating ? qsTr("Generating topic…") : qsTr("Generate topic")
            enabled: !practice.writingBusy
            onClicked: practice.topicRequested()
        }
    }

    Label {
        width: practice.width
        visible: !practice.selectedExercise
        text: qsTr("Generate an essay question to start a new exercise.")
        wrapMode: Text.Wrap
    }

    Label {
        width: practice.width
        visible: !!practice.selectedExercise
        text: practice.selectedExercise ? practice.selectedExercise.topic : ""
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        font.pixelSize: Typography.scaled(18, backend.fontSizePercent, Window.window)
        font.weight: Font.DemiBold
    }

    Label {
        width: practice.width
        visible: !!practice.selectedExercise
        text: qsTr("Refine section sends that answer, its question, the topic, and Wordbook headwords. Submit sends the full essay and topic to the configured model.")
        opacity: 0.78
        font.pixelSize: Typography.scaled(12, backend.fontSizePercent, Window.window)
        wrapMode: Text.Wrap
    }

    readonly property var sections: [
        { key: "introduction", title: qsTr("Introduction"),
          question: qsTr("What is the subject, why is it a problem, and what position will you take?") },
        { key: "argument", title: qsTr("Body paragraph 1"),
          question: qsTr("What is your strongest argument, and what reason or example supports it?") },
        { key: "perspective", title: qsTr("Body paragraph 2"),
          question: qsTr("What argument from a different perspective supports your position?") },
        { key: "counterargument", optional: true, title: qsTr("Body paragraph 3 (optional)"),
          question: qsTr("What might someone on the other side argue, and how would you respond?") },
        { key: "conclusion", title: qsTr("Conclusion"),
          question: qsTr("How would you restate your position and explain why it matters beyond this essay?") }
    ]

    Repeater {
        id: sectionEditors
        model: practice.selectedExercise ? practice.sections : []

        delegate: Column {
            id: section
            required property var modelData
            readonly property var exercise: practice.selectedExercise
            readonly property string feedbackKey: exercise ? exercise.id + "/" + modelData.key : ""
            readonly property var feedback: practice.feedbackBySection[feedbackKey]
            readonly property bool refining: !!exercise && practice.refiningExerciseId === exercise.id
                                             && practice.refiningSection === modelData.key
            readonly property bool requiredSection: !modelData.optional
            readonly property bool missingRequiredAnswer: requiredSection && !response.text.trim().length
            property bool loadingDraft: false
            property bool draftReady: false
            width: practice.width
            spacing: 6

            function focusAnswer() {
                response.forceActiveFocus()
                practice.requiredSectionRequested(section.mapToItem(practice, 0, 0).y)
            }

            function loadDraft() {
                loadingDraft = true
                response.text = exercise ? (exercise.drafts[modelData.key] || "") : ""
                loadingDraft = false
            }

            onExerciseChanged: {
                if (draftReady)
                    loadDraft()
            }
            Component.onCompleted: {
                loadDraft()
                draftReady = true
            }

            RowLayout {
                width: parent.width
                spacing: 4

                Label {
                    text: section.modelData.title
                    font.pixelSize: Typography.scaled(Typography.sectionLabelSize, backend.fontSizePercent, Window.window)
                    font.weight: Font.DemiBold
                    wrapMode: Text.Wrap
                    Layout.maximumWidth: section.width - requiredMarker.width - requiredError.width - 8
                }

                Label {
                    id: requiredMarker
                    visible: section.requiredSection
                    text: "*"
                    color: "#ff777e"
                    font.pixelSize: Typography.scaled(Typography.sectionLabelSize, backend.fontSizePercent, Window.window)
                    font.weight: Font.DemiBold
                }

                Label {
                    id: requiredError
                    visible: practice.showRequired && section.missingRequiredAnswer
                    text: qsTr("(required)")
                    color: "#ff777e"
                }

                Item { Layout.fillWidth: true }
            }

            Label {
                width: parent.width
                text: section.modelData.question
                wrapMode: Text.Wrap
                opacity: 0.78
            }

            TextArea {
                id: response
                width: parent.width
                implicitHeight: Math.max(100, contentHeight + topPadding + bottomPadding)
                placeholderText: qsTr("Write your response…")
                Accessible.name: section.modelData.title
                Accessible.description: section.requiredSection ? qsTr("Required") : ""
                textFormat: TextEdit.PlainText
                wrapMode: TextEdit.Wrap
                selectByMouse: true

                onTextChanged: {
                    if (section.draftReady && !section.loadingDraft && section.exercise) {
                        backend.saveExerciseSection(section.exercise.id, section.modelData.key, text)
                        practice.exerciseSubmitted = false
                        practice.saveStatus = ""
                        practice.submissionError = ""
                    }
                }
            }

            Button {
                ClickCursor {}
                text: section.refining ? qsTr("Refining…") : qsTr("Refine section")
                enabled: !practice.writingBusy && response.text.trim().length > 0
                onClicked: practice.sectionRefinementRequested(section.exercise.id, section.modelData.key,
                    section.exercise.topic, section.modelData.question, response.text)
            }

            Label {
                width: parent.width
                visible: !!section.feedback && !!section.feedback.error
                text: section.feedback ? section.feedback.error : ""
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: "#ff9ba0"
            }

            WritingFeedback {
                width: parent.width
                revision: section.feedback ? section.feedback.revision : ""
                notes: section.feedback ? section.feedback.notes : ""
                original: section.feedback ? section.feedback.original : ""
                draft: response.text
                applied: section.feedback ? section.feedback.applied : false
                onApplyRequested: {
                    response.text = revision
                    const updated = Object.assign({}, practice.feedbackBySection)
                    updated[section.feedbackKey] = Object.assign({}, section.feedback, { applied: true })
                    practice.feedbackBySection = updated
                }
            }
        }
    }

    Flow {
        width: parent.width
        spacing: 8
        visible: !!practice.selectedExercise

        Button {
            ClickCursor {}
            text: qsTr("Save draft")
            onClicked: practice.saveDraft()
        }

        Button {
            ClickCursor {}
            text: practice.submitting ? qsTr("Reviewing essay…")
                : practice.exerciseSubmitted ? qsTr("Submitted") : qsTr("Submit")
            enabled: !practice.exerciseSubmitted && !practice.writingBusy
            onClicked: practice.submitExercise()
        }
    }

    Label {
        width: parent.width
        visible: practice.saveStatus.length > 0
        text: practice.saveStatus
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
    }

    Label {
        width: parent.width
        visible: practice.submissionError.length > 0
        text: practice.submissionError
        color: "#ff777e"
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
    }

    Column {
        width: parent.width
        visible: !!practice.essayReview.overview
        spacing: 8

        Label {
            width: parent.width
            visible: !practice.exerciseSubmitted
            text: qsTr("This review is for an earlier version of the essay.")
            wrapMode: Text.Wrap
        }

        Label {
            text: qsTr("Essay overview")
            font.pixelSize: Typography.scaled(Typography.sectionLabelSize, backend.fontSizePercent, Window.window)
            font.weight: Font.DemiBold
        }

        TextArea {
            width: parent.width
            implicitHeight: Math.max(96, contentHeight + topPadding + bottomPadding)
            text: practice.essayReview.overview || ""
            textFormat: TextEdit.PlainText
            Accessible.name: qsTr("Essay overview")
            wrapMode: TextEdit.Wrap
            readOnly: true
            selectByMouse: true
        }

        Label {
            text: qsTr("Suggested improvements")
            font.pixelSize: Typography.scaled(Typography.sectionLabelSize, backend.fontSizePercent, Window.window)
            font.weight: Font.DemiBold
        }

        TextArea {
            width: parent.width
            implicitHeight: Math.max(96, contentHeight + topPadding + bottomPadding)
            text: practice.essayReview.improvements || ""
            textFormat: TextEdit.PlainText
            Accessible.name: qsTr("Suggested improvements")
            wrapMode: TextEdit.Wrap
            readOnly: true
            selectByMouse: true
        }
    }
}
