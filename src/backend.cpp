#include "backend.h"

#include "dictionary.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QSaveFile>
#include <QUrl>

Backend::Backend(const QString &stateDirectory, QObject *parent)
    : QObject(parent),
      m_stateDirectory(stateDirectory.isEmpty() ? QDir::homePath() + "/.local/state/lexicon"
                                                : stateDirectory),
      m_network(this)
{
    for (const auto &source : Dictionary::sources())
        m_sources << QVariantMap{{"id", source.id}, {"name", source.name}};
    loadState();

    // A source that never answers should say so instead of spinning forever.
    m_timeout.setSingleShot(true);
    m_timeout.setInterval(15000);
    connect(&m_timeout, &QTimer::timeout, this, [this] {
        if (m_reply)
            m_reply->abort();
    });

    // Typing shouldn't fire one request per keystroke.
    m_suggestionTimer.setSingleShot(true);
    m_suggestionTimer.setInterval(220);
    connect(&m_suggestionTimer, &QTimer::timeout, this, [this] {
        if (m_suggestionReply) {
            m_suggestionReply->abort();
            m_suggestionReply->deleteLater();
            m_suggestionReply = nullptr;
        }
        const quint64 request = ++m_suggestionRequest;
        QNetworkRequest suggestionRequest(
            QUrl("https://api.datamuse.com/sug?s=" + QString::fromLatin1(QUrl::toPercentEncoding(m_suggestionQuery))
                 + "&max=8"));
        suggestionRequest.setHeader(QNetworkRequest::UserAgentHeader,
                                    "lexicon/" + QCoreApplication::applicationVersion());
        m_suggestionReply = m_network.get(suggestionRequest);
        auto *reply = m_suggestionReply;
        connect(reply, &QNetworkReply::finished, this, [this, reply, request] {
            if (reply != m_suggestionReply)
                return;
            m_suggestionReply = nullptr;
            reply->deleteLater();
            if (request != m_suggestionRequest || reply->error() != QNetworkReply::NoError)
                return;
            // Suggestions are a convenience, so a miss stays quiet.
            QStringList words;
            for (const QJsonValue &value : QJsonDocument::fromJson(reply->readAll()).array()) {
                const QString word = value.toObject().value("word").toString().trimmed();
                if (!word.isEmpty() && !words.contains(word))
                    words << word;
            }
            setSuggestions(words);
        });
    });
}

QString Backend::sourceName() const
{
    return Dictionary::sourceName(m_source);
}

QString Backend::sourcePage() const
{
    for (const auto &source : Dictionary::sources())
        if (source.id == m_source)
            return source.page;
    return {};
}

void Backend::setSource(const QString &source)
{
    bool known = false;
    for (const auto &candidate : Dictionary::sources())
        known = known || candidate.id == source;
    if (!known || source == m_source)
        return;

    m_source = source;
    saveState();
    emit sourceChanged();

    // Switching sources should show the same word in the new dictionary.
    if (!m_word.isEmpty() && (m_status == "found" || m_status == "missing" || m_status == "error"))
        fetch(m_word);
}

void Backend::search(const QString &text)
{
    const QString word = text.simplified();
    clearSuggestions();
    if (word.isEmpty()) {
        m_word.clear();
        m_entries.clear();
        m_error.clear();
        setStatus("idle");
        emit resultChanged();
        return;
    }
    fetch(word);
}

void Backend::retry()
{
    if (!m_word.isEmpty())
        fetch(m_word);
}

void Backend::fetch(const QString &word)
{
    if (m_reply) {
        m_reply->abort();
        m_reply->deleteLater();
        m_reply = nullptr;
    }
    m_timeout.stop();

    const quint64 request = ++m_request;
    m_word = word;
    m_entries.clear();
    m_error.clear();
    emit resultChanged();
    setStatus("loading");

    QNetworkRequest networkRequest{QUrl(Dictionary::url(m_source, word))};
    networkRequest.setHeader(QNetworkRequest::UserAgentHeader,
                             "lexicon/" + QCoreApplication::applicationVersion() + " (Omarchy)");
    networkRequest.setAttribute(QNetworkRequest::RedirectPolicyAttribute,
                               QNetworkRequest::NoLessSafeRedirectPolicy);

    m_reply = m_network.get(networkRequest);
    auto *reply = m_reply;
    m_timeout.start();
    connect(reply, &QNetworkReply::finished, this, [this, reply, request, word] {
        applyAnswer(reply, request, word);
    });
}

void Backend::applyAnswer(QNetworkReply *reply, quint64 request, const QString &word)
{
    if (reply != m_reply)
        return;
    m_reply = nullptr;
    m_timeout.stop();
    reply->deleteLater();

    // A newer search, or a source switch, already took over the window.
    if (request != m_request)
        return;

    const int code = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    const QNetworkReply::NetworkError networkError = reply->error();

    if (networkError == QNetworkReply::NoError) {
        const QVariantList entries = Dictionary::parse(m_source, word, reply->readAll());
        if (entries.isEmpty()) {
            m_entries.clear();
            setStatus("missing");
            emit resultChanged();
        } else {
            m_entries = entries;
            addToHistory(word);
            setStatus("found");
            emit resultChanged();
        }
        return;
    }

    if (code == 404) {
        m_entries.clear();
        setStatus("missing");
        emit resultChanged();
        return;
    }

    if (networkError == QNetworkReply::OperationCanceledError) {
        m_error = tr("%1 didn't answer. Check your connection and try again.").arg(sourceName());
    } else if (code == 429) {
        m_error = tr("%1 is limiting requests. Try again in a moment.").arg(sourceName());
    } else if (code > 0) {
        m_error = tr("%1 answered with an error (%2).").arg(sourceName()).arg(code);
    } else {
        m_error = tr("Couldn't reach %1. Check your connection.").arg(sourceName());
    }
    m_entries.clear();
    setStatus("error");
    emit resultChanged();
}

void Backend::setStatus(const QString &status)
{
    if (status == m_status)
        return;
    m_status = status;
    emit statusChanged();
}

void Backend::updateSuggestions(const QString &text)
{
    const QString query = text.trimmed();
    if (query.length() < 2 || query.contains(' ')) {
        m_suggestionTimer.stop();
        clearSuggestions();
        return;
    }
    m_suggestionQuery = query;
    m_suggestionTimer.start();
}

void Backend::clearSuggestions()
{
    m_suggestionTimer.stop();
    if (m_suggestionReply) {
        m_suggestionReply->abort();
        m_suggestionReply->deleteLater();
        m_suggestionReply = nullptr;
    }
    ++m_suggestionRequest;
    setSuggestions({});
}

void Backend::setSuggestions(const QStringList &suggestions)
{
    if (suggestions == m_suggestions)
        return;
    m_suggestions = suggestions;
    emit suggestionsChanged();
}

void Backend::addToHistory(const QString &word)
{
    if (word.isEmpty())
        return;
    for (int i = m_history.size() - 1; i >= 0; --i)
        if (m_history.at(i).compare(word, Qt::CaseInsensitive) == 0)
            m_history.removeAt(i);
    m_history.prepend(word);
    while (m_history.size() > 24)
        m_history.removeLast();
    saveState();
    emit historyChanged();
}

void Backend::clearHistory()
{
    if (m_history.isEmpty())
        return;
    m_history.clear();
    saveState();
    emit historyChanged();
}

void Backend::loadState()
{
    QFile file(m_stateDirectory + "/state.json");
    if (!file.open(QIODevice::ReadOnly))
        return;
    const QJsonObject root = QJsonDocument::fromJson(file.readAll()).object();

    const QString source = root.value("source").toString();
    for (const auto &candidate : Dictionary::sources())
        if (candidate.id == source)
            m_source = source;

    for (const QJsonValue &value : root.value("history").toArray()) {
        const QString word = value.toString().trimmed();
        if (!word.isEmpty() && !m_history.contains(word))
            m_history << word;
    }
}

void Backend::saveState()
{
    QDir().mkpath(m_stateDirectory);
    QSaveFile file(m_stateDirectory + "/state.json");
    if (!file.open(QIODevice::WriteOnly))
        return;
    const QJsonObject root{
        {"source", m_source},
        {"history", QJsonArray::fromStringList(m_history)},
    };
    file.write(QJsonDocument(root).toJson(QJsonDocument::Indented));
    file.commit();
}
