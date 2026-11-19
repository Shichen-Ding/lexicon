#pragma once

#include <QNetworkAccessManager>
#include <QObject>
#include <QStringList>
#include <QTimer>
#include <QVariantList>

class QNetworkReply;

// The app's one job: ask a dictionary source for a word and hold the answer
// for the window. Network work lives here; parsing lives in Dictionary.
class Backend : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString word READ word NOTIFY resultChanged)
    Q_PROPERTY(QString status READ status NOTIFY statusChanged)
    Q_PROPERTY(QString error READ error NOTIFY resultChanged)
    Q_PROPERTY(QVariantList entries READ entries NOTIFY resultChanged)
    Q_PROPERTY(QString source READ source WRITE setSource NOTIFY sourceChanged)
    Q_PROPERTY(QString sourceName READ sourceName NOTIFY sourceChanged)
    Q_PROPERTY(QString sourcePage READ sourcePage NOTIFY sourceChanged)
    Q_PROPERTY(QVariantList sources READ sources CONSTANT)
    Q_PROPERTY(QStringList suggestions READ suggestions NOTIFY suggestionsChanged)
    Q_PROPERTY(QStringList history READ history NOTIFY historyChanged)

public:
    // stateDirectory is injectable so tests never touch the real state file.
    explicit Backend(const QString &stateDirectory = {}, QObject *parent = nullptr);

    QString word() const { return m_word; }
    QString status() const { return m_status; }
    QString error() const { return m_error; }
    QVariantList entries() const { return m_entries; }
    QString source() const { return m_source; }
    QString sourceName() const;
    QString sourcePage() const;
    QVariantList sources() const { return m_sources; }
    QStringList suggestions() const { return m_suggestions; }
    QStringList history() const { return m_history; }

    void setSource(const QString &source);

    Q_INVOKABLE void search(const QString &text);
    Q_INVOKABLE void retry();
    Q_INVOKABLE void updateSuggestions(const QString &text);
    Q_INVOKABLE void clearSuggestions();
    Q_INVOKABLE void clearHistory();

signals:
    void resultChanged();
    void statusChanged();
    void sourceChanged();
    void suggestionsChanged();
    void historyChanged();

private:
    void fetch(const QString &word);
    void applyAnswer(QNetworkReply *reply, quint64 request, const QString &word);
    void setStatus(const QString &status);
    void setSuggestions(const QStringList &suggestions);
    void addToHistory(const QString &word);
    void loadState();
    void saveState();

    QString m_stateDirectory;
    QString m_source = "wiktionary";
    QString m_word;
    QString m_status = "idle";
    QString m_error;
    QVariantList m_entries;
    QVariantList m_sources;
    QStringList m_suggestions;
    QStringList m_history;

    QNetworkAccessManager m_network;
    QNetworkReply *m_reply = nullptr;
    quint64 m_request = 0;
    QTimer m_timeout;

    QNetworkReply *m_suggestionReply = nullptr;
    quint64 m_suggestionRequest = 0;
    QString m_suggestionQuery;
    QTimer m_suggestionTimer;
};
