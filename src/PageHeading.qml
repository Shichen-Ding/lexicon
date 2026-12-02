import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Typography.js" as Typography

RowLayout {
    id: heading
    required property string title
    required property string page
    spacing: 8

    Image {
        source: "qrc:/icons/" + heading.page + ".svg"
        Layout.preferredWidth: 24
        Layout.preferredHeight: 24
    }

    Label {
        Layout.fillWidth: true
        text: heading.title
        font.pixelSize: Typography.scaled(24, backend.fontSizePercent, Window.window)
        font.weight: Font.DemiBold
        wrapMode: Text.Wrap
    }
}
