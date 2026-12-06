import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    visible: backend.checkingForUpdates || backend.installingUpdate

    ProgressBar {
        Layout.fillWidth: true
        indeterminate: backend.updateProgress < 0
        value: Math.max(0, backend.updateProgress)
        Accessible.name: backend.updateStatus
    }

    Label {
        Layout.fillWidth: true
        visible: text.length > 0
        text: backend.updateDetail
        wrapMode: Text.Wrap
    }
}
