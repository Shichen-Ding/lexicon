#pragma once

#include <QCache>
#include <QJsonArray>
#include <QJsonObject>
#include <QLockFile>
#include <QFileSystemWatcher>
#include <QProcess>
#include <memory>
#include <QNetworkAccessManager>
#include <QSet>
#include <QSettings>
#include <QObject>
#include <QStringList>
#include <QTimer>
#include <QVariantList>
#include <functional>

class QNetworkReply;
struct DictionarySource;

// The app's one job: ask a dictionary source for a word and hold the answer
// for the window. Network work lives here; parsing lives in Dictionary.
class Backend : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool refiningWriting READ refiningWriting NOTIFY refiningWritingChanged)
    Q_PROPERTY(QString word READ word NOTIFY resultChanged)
    Q_PROPERTY(QString correctedFrom READ correctedFrom NOTIFY resultChanged)
    Q_PROPERTY(QString spellingHint READ spellingHint NOTIFY resultChanged)
    Q_PROPERTY(QString status READ status NOTIFY statusChanged)
    Q_PROPERTY(QString error READ error NOTIFY resultChanged)
    Q_PROPERTY(QVariantList entries READ entries NOTIFY resultChanged)
    Q_PROPERTY(int wordbookSortOrder READ wordbookSortOrder WRITE setWordbookSortOrder NOTIFY wordbookSortOrderChanged)
    Q_PROPERTY(int fontSizePercent READ fontSizePercent WRITE setFontSizePercent NOTIFY fontSizePercentChanged)
    Q_PROPERTY(bool animationsEnabled READ animationsEnabled WRITE setAnimationsEnabled NOTIFY animationsEnabledChanged)
    Q_PROPERTY(QString accentOverride READ accentOverride WRITE setAccentOverride NOTIFY accentOverrideChanged)
    Q_PROPERTY(QString source READ source WRITE setSource NOTIFY sourceChanged)
    Q_PROPERTY(QString sourceName READ sourceName NOTIFY sourceChanged)
    Q_PROPERTY(QString sourcePage READ sourcePage NOTIFY sourceChanged)
    Q_PROPERTY(QVariantList sources READ sources CONSTANT)
    Q_PROPERTY(QVariantList enabledSources READ enabledSources NOTIFY enabledSourcesChanged)
    Q_PROPERTY(QStringList suggestions READ suggestions NOTIFY suggestionsChanged)
    Q_PROPERTY(QStringList phraseMatches READ phraseMatches NOTIFY resultChanged)
    Q_PROPERTY(bool lookingForPhraseMatches READ lookingForPhraseMatches NOTIFY resultChanged)
    Q_PROPERTY(QVariantMap shortcuts READ shortcuts NOTIFY shortcutsChanged)
    Q_PROPERTY(QStringList history READ history NOTIFY historyChanged)
    Q_PROPERTY(int frequencyYear READ frequencyYear CONSTANT)
    Q_PROPERTY(bool scanningWordForms READ scanningWordForms NOTIFY scanningWordFormsChanged)
    Q_PROPERTY(QVariantList dictionarySenses READ dictionarySenses NOTIFY dictionarySensesChanged)
    Q_PROPERTY(QString savedContextDefinition READ savedContextDefinition NOTIFY dictionarySensesChanged)
    Q_PROPERTY(QVariantList notebook READ notebook NOTIFY notebookChanged)
    Q_PROPERTY(bool checkingForUpdates READ checkingForUpdates NOTIFY updateCheckChanged)
    Q_PROPERTY(bool installingUpdate READ installingUpdate NOTIFY updateCheckChanged)
    Q_PROPERTY(bool updatePending READ updatePending NOTIFY updateCheckChanged)
    Q_PROPERTY(bool canInstallUpdate READ canInstallUpdate NOTIFY updateCheckChanged)
    Q_PROPERTY(bool automaticUpdates READ automaticUpdates WRITE setAutomaticUpdates NOTIFY automaticUpdatesChanged)
    Q_PROPERTY(bool preferUpdateMirror READ preferUpdateMirror WRITE setPreferUpdateMirror NOTIFY preferUpdateMirrorChanged)
    Q_PROPERTY(QString whatsNew READ whatsNew CONSTANT)
    Q_PROPERTY(QString updateStatus READ updateStatus NOTIFY updateCheckChanged)
    Q_PROPERTY(double updateProgress READ updateProgress NOTIFY updateCheckChanged)
    Q_PROPERTY(QString updateDetail READ updateDetail NOTIFY updateCheckChanged)
    Q_PROPERTY(bool githubSyncEnabled READ githubSyncEnabled NOTIFY githubSyncChanged)
    Q_PROPERTY(bool githubSyncBusy READ githubSyncBusy NOTIFY githubSyncChanged)
    Q_PROPERTY(QString githubSyncStatus READ githubSyncStatus NOTIFY githubSyncChanged)
    Q_PROPERTY(QString githubSyncConflict READ githubSyncConflict NOTIFY githubSyncChanged)
    Q_PROPERTY(bool githubLoginActive READ githubLoginActive NOTIFY githubSyncChanged)
    Q_PROPERTY(QString githubLoginCode READ githubLoginCode NOTIFY githubSyncChanged)
    Q_PROPERTY(QString githubLoginUrl READ githubLoginUrl NOTIFY githubSyncChanged)

public:
    // stateDirectory is injectable so tests never touch the real state file.
    explicit Backend(const QString &stateDirectory = {}, QObject *parent = nullptr);
    ~Backend() override;

    QString word() const { return m_word; }
    QString correctedFrom() const { return m_correctedFrom; }
    QString spellingHint() const { return m_spellingHint; }
    QString status() const { return m_status; }
    QString error() const { return m_error; }
    QVariantList entries() const { return m_entries; }
    QString source() const { return m_source; }
    QString sourceName() const;
    QString sourcePage() const;
    QVariantList sources() const { return m_sources; }
    QVariantList enabledSources() const;
    Q_INVOKABLE void setDictionaryEnabled(const QString &source, bool enabled);
    QStringList suggestions() const { return m_suggestions; }
    QStringList phraseMatches() const { return m_phraseMatches; }
    bool lookingForPhraseMatches() const { return m_phraseReply != nullptr; }
    QVariantMap shortcuts() const { return m_shortcuts; }
    Q_INVOKABLE QString shortcutKey(int key, int modifiers) const;
    Q_INVOKABLE QString setShortcut(const QString &action, const QString &key);
    Q_INVOKABLE QString resetShortcuts();
    QStringList history() const { return m_history; }
    QVariantList notebook() const { return m_notebook; }
    QVariantList dictionarySenses() const;
    QString savedContextDefinition() const;
    Q_INVOKABLE bool rememberContextDefinition(const QString &word, const QString &definition);

    bool checkingForUpdates() const { return m_releaseCheck != nullptr; }
    QString updateStatus() const { return m_updateStatus; }
    double updateProgress() const;
    QString updateDetail() const;
    Q_INVOKABLE void checkForUpdates(bool manual);
    bool installingUpdate() const { return m_installingUpdate; }
    bool updatePending() const { return !m_pendingUpdateVersion.isEmpty(); }
    bool canInstallUpdate() const { return !m_updateAsset.isEmpty(); }
    Q_INVOKABLE void installUpdate(bool background = false, bool useMirror = false);
    bool automaticUpdates() const { return m_automaticUpdates; }
    bool preferUpdateMirror() const;
    void setPreferUpdateMirror(bool enabled);
    void setAutomaticUpdates(bool enabled);
    QString whatsNew() const { return m_whatsNew; }
    Q_INVOKABLE void dismissWhatsNew();
    bool githubSyncEnabled() const { return m_syncState.value("enabled").toBool(); }
    bool githubSyncBusy() const { return bool(m_syncLock); }
    QString githubSyncStatus() const { return m_syncStatus; }
    QString githubSyncConflict() const { return m_syncConflict; }
    bool githubLoginActive() const { return m_loginActive; }
    QString githubLoginCode() const { return m_loginCode; }
    QString githubLoginUrl() const { return m_loginUrl; }
    Q_INVOKABLE void syncWithGitHub();
    Q_INVOKABLE void disconnectGitHub();
    Q_INVOKABLE void cancelGitHubSignIn();
    Q_INVOKABLE void resolveGitHubConflict(bool keepLocal);

    int frequencyYear() const { return 2020; }
    Q_INVOKABLE double wordFrequency(const QString &word) const;
    Q_INVOKABLE bool requestWordFrequency(const QString &word);
    Q_INVOKABLE QUrl frequencyPage(const QString &word) const;

    int wordbookSortOrder() const { return m_wordbookSortOrder; }
    void setWordbookSortOrder(int order);
    int fontSizePercent() const { return m_fontSizePercent; }
    void setFontSizePercent(int percent);
    bool animationsEnabled() const { return m_animationsEnabled; }
    void setAnimationsEnabled(bool enabled);
    QString accentOverride() const { return m_accentOverride; }
    void setAccentOverride(const QString &color);
    void setSource(const QString &source);

    Q_INVOKABLE void search(const QString &text, const QString &source = {},
                            const QString &contextMeaning = {}, const QString &sentence = {});
    Q_INVOKABLE QVariantMap closestContextEntry(const QString &word, const QVariantList &entries,
                                                const QString &meaning, const QString &sentence) const;
    Q_INVOKABLE void searchOriginalSpelling();
    Q_INVOKABLE void retry();
    Q_INVOKABLE void updateSuggestions(const QString &text);
    Q_INVOKABLE void clearSuggestions();
    Q_INVOKABLE void clearHistory();
    bool scanningWordForms() const { return m_scanningWordForms; }
    Q_INVOKABLE void enableAutomaticWordForms();
    Q_INVOKABLE void retryWordForms();
    Q_INVOKABLE QStringList savedWordForms(const QString &word) const;
    Q_INVOKABLE QString cachedSentenceLinks(const QString &key, const QString &signature) const;
    Q_INVOKABLE void cacheSentenceLinks(const QString &key, const QString &signature, const QString &text);
    bool refiningWriting() const { return m_writingReply != nullptr; }
    Q_INVOKABLE QString writingDraft() const;
    Q_INVOKABLE void saveWritingDraft(const QString &text);
    Q_INVOKABLE QVariantMap writingProvider() const;
    Q_INVOKABLE void saveWritingProvider(const QString &endpoint, const QString &model);
    Q_INVOKABLE void loadWritingKey(const QString &endpoint);
    Q_INVOKABLE void saveWritingKey(const QString &endpoint, const QString &key);
    Q_INVOKABLE bool restoreSentenceAnalysis(const QString &sentence);
    Q_INVOKABLE void analyzeSentence(const QString &sentence, const QString &endpoint,
                                     const QString &model, const QString &apiKey, bool regenerate = false);
    Q_INVOKABLE void refineDefinition(int id, const QString &word, const QString &partOfSpeech,
                                      const QString &originalDefinition, const QString &displayedDefinition,
                                      const QString &source, const QString &endpoint,
                                      const QString &model, const QString &apiKey);
    Q_INVOKABLE bool restoreDefinition(const QString &word, const QString &partOfSpeech,
                                       const QString &originalDefinition);
    Q_INVOKABLE void refineWriting(const QString &draft, const QString &endpoint,
                                   const QString &model, const QString &apiKey,
                                   const QVariantMap &exercise = {});
    Q_INVOKABLE QVariantList writingExercises();
    Q_INVOKABLE void generateWritingExercise(const QString &endpoint, const QString &model, const QString &apiKey);
    Q_INVOKABLE QString saveWritingExerciseDraft(const QString &id);
    Q_INVOKABLE void submitWritingExercise(const QString &id, const QString &endpoint,
                                           const QString &model, const QString &apiKey);
    Q_INVOKABLE void saveExerciseSection(const QString &id, const QString &section, const QString &text);
    Q_INVOKABLE void copySentence(const QString &sentence) const;
    Q_INVOKABLE bool saveSentence(const QString &word, const QString &partOfSpeech,
                                  const QString &definition, const QString &sentence,
                                  const QString &source = {});
    Q_INVOKABLE bool reviseSentence(const QString &word, const QString &partOfSpeech,
                                    const QString &definition, const QString &original,
                                    const QString &sentence);
    Q_INVOKABLE bool deleteSentence(const QString &word, const QString &partOfSpeech,
                                    const QString &definition, const QString &sentence);

    Q_INVOKABLE bool importNotebook(const QUrl &source);
    Q_INVOKABLE bool exportNotebook(const QUrl &destination, const QVariantList &entries) const;
    Q_INVOKABLE bool renameNotebookWord(const QString &word, const QString &replacement);
    Q_INVOKABLE bool deleteNotebookWord(const QString &word);
    Q_INVOKABLE QString setWordFamily(const QString &word, const QString &family, bool member);

signals:
    void resultChanged();
    void statusChanged();
    void sourceChanged();
    void enabledSourcesChanged();
    void fontSizePercentChanged();
    void animationsEnabledChanged();
    void accentOverrideChanged();
    void wordbookSortOrderChanged();
    void suggestionsChanged();
    void historyChanged();
    void shortcutsChanged();
    void notebookChanged();
    void dictionarySensesChanged();
    void savedRecordsChanged();
    void refiningWritingChanged();
    void sentenceAnalyzed(const QVariantList &items, const QString &error);
    void definitionRefined(int id, const QString &error);
    void writingExerciseGenerated(const QVariantMap &exercise, const QString &error);
    void writingExerciseReviewed(const QString &id, const QVariantMap &review, const QString &error);
    void writingKeySaved(const QString &endpoint);
    void writingKeyLoaded(const QString &endpoint, const QString &key);
    void writingKeyStorageError(const QString &endpoint, const QString &message);
    void writingRefined(const QString &draft, const QString &text,
                        const QString &notes, const QString &error);
    void scanningWordFormsChanged();
    void wordFormsScanFinished(int failures);
    void githubSyncChanged();
    void updateCheckChanged();
    void automaticUpdatesChanged();
    void preferUpdateMirrorChanged();
    void updateAvailable(const QString &version, const QString &releaseUrl);
    void wordFrequencyChanged(const QString &word);

private:
    QList<DictionarySource> activeDictionaries() const;
    void ensureEnabledSource();
    bool changeSource(const QString &source);
    void fetch(const QString &word, const QVariantList &legacySenses = {}, const QString &spellingHint = {},
               const QString &contextMeaning = {}, const QString &sentence = {});
    void fetchContextSources(const QString &word, const QString &meaning, const QString &sentence, quint64 request);
    void showEntries(const QString &word, const QVariantList &entries);
    bool saveRefinedDefinition(const QString &word, const QString &partOfSpeech,
                               const QString &originalDefinition, const QString &definition,
                               const QString &source);
    bool writeSentence(const QString &word, const QString &partOfSpeech,
                       const QString &definition, const QString &sentence,
                       const QString &source, const QString &original);
    void requestWritingCompletion(const QString &endpoint, const QString &model, const QString &apiKey,
                                  const QString &instructions, const QJsonObject &input,
                                  std::function<void(const QJsonObject &, const QString &)> completed);
    void runWritingKeyring(const QString &endpoint, bool lookup, const QString &key);
    void lookInOtherDictionaries(const QString &word);
    void showMissing(const QString &word);
    void trySpellingCorrection(const QString &word);
    void verifySpellingCandidates(const QString &word, QStringList candidates, quint64 request);
    void applyAnswer(QNetworkReply *reply, quint64 request, const QString &word);
    void setStatus(const QString &status);
    void setSuggestions(const QStringList &suggestions);
    QStringList savedContextSuggestions(const QString &query) const;
    void addToHistory(const QStringList &words);
    void mergeHistory(const QJsonObject &remote);
    void rebuildHistory();
    void setSavedRecords(const QVariantList &records);
    bool updateNotebook(const std::function<bool(QVariantList &)> &change);
    void loadState();
    void saveState();
    void loadShortcuts();
    QString saveShortcuts(const QVariantMap &shortcuts);

    static bool validNotebook(const QVariantList &entries);
    void initGitHubSync();
    bool readGitHubState();
    bool saveGitHubState(const QJsonObject &state);
    void startGitHubSync(bool allowLogin);
    void runGitHub(const QStringList &arguments,
                   std::function<void(bool, int, const QJsonObject &)> done,
                   const QJsonObject &input = {}, bool login = false);
    void findGitHubRepository(const QString &owner);
    void useGitHubRepository(const QString &owner, const QJsonObject &repo);
    void downloadGitHubNotebook(const QString &endpoint, const QString &historyError);
    void syncGitHubNotebook(const QString &endpoint, const QJsonArray &remote, const QString &sha,
                            const QString &historyError);
    void syncGitHubHistory(const QString &endpoint, std::function<void(const QString &)> done);
    void finishGitHubSync(const QString &status);

    QString m_stateDirectory;
    QJsonObject m_syncState;
    QTimer m_syncTimer;
    QTimer m_syncAfterEdit;
    QProcess m_gitHub;
    QProcess *m_releaseCheck = nullptr;
    QProcess *m_updateProcess = nullptr;
    QJsonObject m_updateAsset;
    bool m_installingUpdate = false;
    bool m_automaticUpdates = false;
    QString m_updateVersion;
    QString m_updateNotes;
    QString m_pendingUpdateVersion;
    QString m_whatsNew;
    void runUpdateProcess(const QString &program, const QStringList &arguments, int timeout,
                          std::function<void(bool, const QByteArray &)> done,
                          const QString &outputPath = {});
    void updateFailed(const QString &message);
    void restartAfterUpdate();
    void finishBackgroundUpdate(const QString &version);
    void loadWhatsNew();
    void saveUpdateNotes();
    QString m_updateStatus;
    QString m_updateDetail;
    qint64 m_updateBytes = 0;
    qint64 m_updateTotalBytes = 0;
    QString m_lastOfferedUpdate;
    QTimer m_gitHubTimeout;
    std::unique_ptr<QLockFile> m_syncLock;
    QString m_syncStatus;
    bool m_loginActive = false;
    QString m_loginCode;
    QString m_loginUrl;
    QString m_syncConflict;
    QJsonValue m_conflictLocal;
    QJsonValue m_conflictRemote;
    struct SyncResolution {
        QJsonValue local;
        QJsonValue remote;
        bool keepLocal;
    };
    QHash<QString, SyncResolution> m_syncResolutions;
    int m_fontSizePercent = 100;
    bool m_animationsEnabled = true;
    QString m_accentOverride;
    int m_wordbookSortOrder = 0;
    QString m_source = "wiktionary";
    QString m_word;
    QString m_correctedFrom;
    QString m_spellingHint;
    QString m_status = "idle";
    QString m_error;
    QVariantList m_entries;
    QVariantList m_sources;
    QSet<QString> m_disabledSources;
    QString m_contextMeaning;
    QString m_contextSentence;
    QStringList m_suggestions;
    QStringList m_history;
    QJsonObject m_historyState;
    QVariantMap m_shortcuts;
    QStringList m_phraseMatches;
    QVariantList m_notebook;
    QVariantList m_savedRecords;

    QString frequencyKey(const QString &term) const;
    QSettings m_savedFrequencies;
    QSettings m_savedLinks;
    QSettings m_writingSettings;
    QSettings m_dictionarySettings;
    QFileSystemWatcher m_dictionarySettingsWatcher;
    void reloadDictionarySettings();
    QStringList m_wordsToScan;
    bool m_scanningWordForms = false;
    QSet<QString> m_wordFormFailures;
    QSet<QString> m_queuedWordForms;
    void queueWordForms();
    void scanNextWordForm();
    QCache<QString, double> m_wordFrequencies{256};
    QSet<QString> m_frequencyRequests;
    QNetworkAccessManager m_network;
    QNetworkReply *m_writingReply = nullptr;
    QNetworkReply *m_reply = nullptr;
    QNetworkReply *m_phraseReply = nullptr;
    quint64 m_request = 0;
    QTimer m_timeout;

    QNetworkReply *m_suggestionReply = nullptr;
    quint64 m_suggestionRequest = 0;
    QString m_suggestionQuery;
    QTimer m_suggestionTimer;
};
