import QtQuick
import QtQuick.Controls
import "Typography.js" as Typography

Column {
    id: feedback
    required property string revision
    required property string notes
    required property string original
    required property string draft
    property bool applied: false
    signal applyRequested()
    visible: feedback.revision.length > 0
    spacing: 8

    Label {
        text: qsTr("Suggested revision")
        font.pixelSize: Typography.scaled(Typography.sectionLabelSize, backend.fontSizePercent, Window.window)
        font.weight: Font.DemiBold
    }

    TextArea {
        width: parent.width
        implicitHeight: Math.max(120, contentHeight + topPadding + bottomPadding)
        text: feedback.revision
        textFormat: TextEdit.PlainText
        Accessible.name: qsTr("Suggested revision")
        wrapMode: TextEdit.Wrap
        readOnly: true
        selectByMouse: true
    }

    Button {
        ClickCursor {}
        text: feedback.applied ? qsTr("Applied") : qsTr("Apply revision")
        enabled: !feedback.applied && feedback.draft === feedback.original
        onClicked: feedback.applyRequested()
    }

    Label {
        width: parent.width
        visible: !feedback.applied && feedback.draft !== feedback.original
        text: qsTr("The draft has changed. Copy any suggestions you want to keep.")
        wrapMode: Text.Wrap
    }

    Label {
        text: qsTr("Editor’s notes")
        font.pixelSize: Typography.scaled(Typography.sectionLabelSize, backend.fontSizePercent, Window.window)
        font.weight: Font.DemiBold
    }

    TextArea {
        width: parent.width
        implicitHeight: Math.max(96, contentHeight + topPadding + bottomPadding)
        text: feedback.notes
        textFormat: TextEdit.PlainText
        Accessible.name: qsTr("Editor’s notes")
        wrapMode: TextEdit.Wrap
        readOnly: true
        selectByMouse: true
    }
}
