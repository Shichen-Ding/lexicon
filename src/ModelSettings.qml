import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: settings

    readonly property string deepSeekEndpoint: "https://api.deepseek.com/chat/completions"
    readonly property string deepSeekModel: "deepseek-flash"
    property var provider: backend.writingProvider()
    property string apiKey: ""
    property bool loadingKey: false
    property bool savingKey: false
    property string status: ""
    readonly property bool busy: backend.refiningWriting || loadingKey || savingKey
    signal setupRequested()

    function restoreKey() {
        if (provider.endpoint) {
            loadingKey = true
            backend.loadWritingKey(provider.endpoint)
        }
    }

    function modelReady() {
        if (busy)
            return false
        if (!provider.endpoint || !provider.model || (provider.endpoint === deepSeekEndpoint && !apiKey)) {
            setupRequested()
            return false
        }
        return true
    }

    function loadFields() {
        providerType.currentIndex = !provider.endpoint || provider.endpoint === deepSeekEndpoint ? 0 : 1
        endpoint.text = provider.endpoint
        model.text = provider.model
        key.text = apiKey
    }

    function save() {
        const previousEndpoint = provider.endpoint
        const previousKey = apiKey
        backend.saveWritingProvider(providerType.currentIndex === 0 ? deepSeekEndpoint : endpoint.text,
                                    providerType.currentIndex === 0 ? deepSeekModel : model.text)
        provider = backend.writingProvider()
        apiKey = key.text.trim()
        status = qsTr("Model settings saved.")
        if (provider.endpoint && (apiKey || (previousEndpoint === provider.endpoint && previousKey))) {
            savingKey = true
            backend.saveWritingKey(provider.endpoint, apiKey)
        } else if (previousEndpoint !== provider.endpoint) {
            restoreKey()
        }
    }

    Component.onCompleted: restoreKey()
    onVisibleChanged: {
        if (visible)
            loadFields()
        else
            key.clear()
    }

    Connections {
        target: backend

        function onWritingKeyLoaded(endpoint, key) {
            if (endpoint === settings.provider.endpoint) {
                settings.apiKey = key
                settings.loadingKey = false
                if (settings.visible)
                    settings.loadFields()
            }
        }

        function onWritingKeySaved(endpoint) {
            if (endpoint === settings.provider.endpoint)
                settings.savingKey = false
        }

        function onWritingKeyStorageError(endpoint, message) {
            if (endpoint === settings.provider.endpoint) {
                settings.savingKey = false
                settings.status = message
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        enabled: !settings.loadingKey && !settings.savingKey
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
                if (text.trim() !== settings.provider.endpoint && key.text === settings.apiKey)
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

        Button {
            ClickCursor {}
            text: qsTr("Save model settings")
            enabled: providerType.currentIndex === 0 ? key.text.trim().length > 0
                : endpoint.text.trim().length > 0 && model.text.trim().length > 0
            onClicked: settings.save()
        }
    }

    Label {
        Layout.fillWidth: true
        visible: text.length > 0
        text: settings.status
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
    }
}
