#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QNetworkProxy>
#include <QNetworkReply>
#include <QTcpServer>
#include <QTcpSocket>
#include <QTemporaryDir>
#include <QtTest>

#include "backend.h"
#include "dictionary.h"
#include "theme.h"
#include "translator.h"

class LexiconTests : public QObject {
    Q_OBJECT

private slots:
    void sourcesHaveDistinctIds()
    {
        const auto sources = Dictionary::sources();
        QCOMPARE(sources.size(), 4);
        QStringList ids;
        for (const auto &source : sources) {
            QVERIFY(!source.id.isEmpty());
            QVERIFY(!source.name.isEmpty());
            ids << source.id;
        }
        ids.removeDuplicates();
        QCOMPARE(ids.size(), 4);
    }

    void cambridgeUsesPhraseSlugsAndParsesDefinitions()
    {
        QCOMPARE(Dictionary::url("cambridge", " Never   hear the end of it "),
                 QString("https://dictionary-api.eliaschen.dev/api/dictionary/en/never-hear-the-end-of-it"));
        const auto entries = Dictionary::parse("cambridge", "bank", R"({
            "word": "bank",
            "definition": [
                {"pos":"noun","text":"A financial institution","example":[{"text":"The bank opens at nine."}]},
                {"pos":"verb","text":"To deposit money"},
                {"pos":"noun","text":"The ground beside a river"}
            ],
            "pronunciation":[{"pos":"verb, noun","lang":"us","pron":"/bæŋk/"}]
        })");
        QCOMPARE(entries.size(), 2);
        const auto noun = entries.first().toMap();
        QCOMPARE(noun.value("partOfSpeech").toString(), QString("noun"));
        QCOMPARE(noun.value("pronunciations").toStringList(), QStringList{"/bæŋk/"});
        const auto senses = noun.value("senses").toList();
        QCOMPARE(senses.size(), 2);
        const auto example = senses.first().toMap().value("examples").toStringList();
        QCOMPARE(example, QStringList{"The bank opens at nine."});
        QVERIFY(Dictionary::parse("cambridge", "missing", R"({"error":"word not found"})").isEmpty());
    }

    void cambridgeMergesDuplicateDefinitionsAndKeepsExamples()
    {
        const auto entries = Dictionary::parse("cambridge", "dart", R"({
            "word":"dart",
            "definition":[
                {"pos":"verb","text":"to move quickly or suddenly: ","example":[{"text":"He darted out."}]},
                {"pos":"verb","text":"to look quickly"},
                {"pos":"verb","text":"to move quickly or suddenly:","example":[{"text":"He darted out."},{"text":"She darted away."}]},
                {"pos":"noun","text":"a quick movement"}
            ]
        })");
        QCOMPARE(entries.size(), 2);
        const auto verbs = entries.first().toMap().value("senses").toList();
        QCOMPARE(verbs.size(), 2);
        QCOMPARE(verbs.first().toMap().value("examples").toStringList(),
                 QStringList({"He darted out.", "She darted away."}));
        QCOMPARE(verbs.last().toMap().value("definition").toString(), QString("to look quickly"));
    }

    void cambridgeRejectsDefinitionsForAnotherHeadword()
    {
        const QByteArray top = R"({"word":"top","definition":[{"pos":"noun","text":"The highest part"}]})";
        QVERIFY(Dictionary::parse("cambridge", "off the hour", top).isEmpty());
        QVERIFY(!Dictionary::parse("cambridge", "TOP", top).isEmpty());

        const QByteArray phrase = R"({"word":"on-the-hour","definition":[{"pos":"phrase","text":"At the start of each hour"}]})";
        QVERIFY(!Dictionary::parse("cambridge", "On the hour", phrase).isEmpty());
    }

    void urlsEncodeTheWord()
    {
        QCOMPARE(Dictionary::url("freedictionary", "ice cream"),
                 QString("https://api.dictionaryapi.dev/api/v2/entries/en/ice%20cream"));
        QVERIFY(Dictionary::url("wiktionary", "ice cream")
                .endsWith("/api/v1/entries/en/ice%20cream"));
        QVERIFY(Dictionary::url("wordnet", "ice cream").contains("sp=ice%20cream"));
    }

    void wiktionaryAnswerBecomesEntries()
    {
        const auto entries = Dictionary::parse("wiktionary", "hello", R"({
            "word": "hello",
            "entries": [
                {
                    "language": {"code": "en", "name": "English"},
                    "partOfSpeech": "interjection",
                    "pronunciations": [
                        {"type": "ipa", "text": "/həˈloʊ/"},
                        {"type": "ipa", "text": "/həˈloʊ/"},
                        {"type": "audio", "text": "hello.mp3"}
                    ],
                    "forms": [{"word": "hullo"}],
                    "senses": [{
                        "definition": "A greeting.",
                        "examples": ["Hello, everyone."],
                        "tags": [],
                        "synonyms": [],
                        "antonyms": [],
                        "subsenses": [{"definition": "A telephone greeting."}]
                    }],
                    "synonyms": ["hi", "hey"],
                    "antonyms": ["goodbye"]
                },
                {
                    "language": {"code": "fr", "name": "French"},
                    "partOfSpeech": "noun",
                    "senses": [{"definition": "Une salutation."}]
                }
            ]
        })");

        // The French entry is not this app's business.
        QCOMPARE(entries.size(), 1);
        const QVariantMap entry = entries.first().toMap();
        QCOMPARE(entry.value("partOfSpeech").toString(), QString("interjection"));
        QCOMPARE(entry.value("senses").toList().size(), 2);
        QCOMPARE(entry.value("senses").toList().at(1).toMap().value("definition").toString(),
                 QString("A telephone greeting."));
        QCOMPARE(entry.value("pronunciations").toStringList(), QStringList{"/həˈloʊ/"});
        QCOMPARE(entry.value("forms").toStringList(), QStringList{"hullo"});
        QCOMPARE(entry.value("synonyms").toStringList(), QStringList({"hi", "hey"}));
    }

    void freeDictionaryAnswerBecomesEntries()
    {
        const auto entries = Dictionary::parse("freedictionary", "hello", R"([{
            "word": "hello",
            "phonetic": "/həˈloʊ/",
            "phonetics": [{"text": "/həˈləʊ/"}, {"text": "/həˈloʊ/"}],
            "meanings": [{
                "partOfSpeech": "noun",
                "definitions": [{
                    "definition": "A greeting.",
                    "example": "Hello!",
                    "synonyms": ["greeting"],
                    "antonyms": []
                }],
                "synonyms": ["salutation"],
                "antonyms": ["farewell"]
            }]
        }])");

        QCOMPARE(entries.size(), 1);
        const QVariantMap entry = entries.first().toMap();
        QCOMPARE(entry.value("partOfSpeech").toString(), QString("noun"));
        QCOMPARE(entry.value("pronunciations").toStringList(), QStringList({"/həˈloʊ/", "/həˈləʊ/"}));
        const QVariantList senses = entry.value("senses").toList();
        QCOMPARE(senses.size(), 1);
        QCOMPARE(senses.first().toMap().value("examples").toStringList(), QStringList{"Hello!"});
        QCOMPARE(entry.value("synonyms").toStringList(), QStringList({"salutation", "greeting"}));
        QCOMPARE(entry.value("antonyms").toStringList(), QStringList{"farewell"});
    }

    void datamuseAnswerKeepsOnlyTheAskedWord()
    {
        const QByteArray answer = R"([
            {"word": "hell", "tags": ["n"], "defs": ["n\tA place of torment."]},
            {"word": "Hello", "tags": ["n", "v"], "defs": [
                "n\tA greeting.",
                "v\tTo greet.",
                "n\tA cry of surprise."
            ]}
        ])";

        const auto entries = Dictionary::parse("wordnet", "hello", answer);
        QCOMPARE(entries.size(), 2);
        QCOMPARE(entries.at(0).toMap().value("partOfSpeech").toString(), QString("noun"));
        QCOMPARE(entries.at(1).toMap().value("partOfSpeech").toString(), QString("verb"));
        QCOMPARE(entries.at(0).toMap().value("senses").toList().size(), 2);
        QCOMPARE(entries.at(1).toMap().value("senses").toList().size(), 1);

        // "hello" is not in an answer for another word: no definitions rather
        // than the nearest neighbour.
        QVERIFY(Dictionary::parse("wordnet", "helicopter", answer).isEmpty());
    }

    void malformedAnswersAreEmpty()
    {
        QVERIFY(Dictionary::parse("wiktionary", "hello", "not json").isEmpty());
        QVERIFY(Dictionary::parse("freedictionary", "hello", R"({"title": "No Definitions Found"})").isEmpty());
        QVERIFY(Dictionary::parse("wordnet", "hello", "[]").isEmpty());
    }

    void backendStartsWithWiktionary()
    {
        QTemporaryDir dir;
        Backend backend(dir.path());
        QCOMPARE(backend.source(), QString("wiktionary"));
        QCOMPARE(backend.sourceName(), QString("Wiktionary"));
        QCOMPARE(backend.status(), QString("idle"));
        QCOMPARE(backend.sources().size(), 4);
    }

    void wordbookSortOrderSurvivesRestart()
    {
        QTemporaryDir dir;
        Backend backend(dir.path());
        QCOMPARE(backend.wordbookSortOrder(), 0);
        backend.setWordbookSortOrder(4);
        backend.setWordbookSortOrder(-1);
        QCOMPARE(backend.wordbookSortOrder(), 4);

        Backend reopened(dir.path());
        QCOMPARE(reopened.wordbookSortOrder(), 4);
        reopened.setWordbookSortOrder(1);
        QCOMPARE(Backend(dir.path()).wordbookSortOrder(), 1);
    }

    void animationsPreferenceSurvivesRestart()
    {
        QTemporaryDir dir;
        {
            Backend backend(dir.path());
            QVERIFY(backend.animationsEnabled());
            backend.setAnimationsEnabled(false);
        }
        Backend reopened(dir.path());
        QVERIFY(!reopened.animationsEnabled());
        reopened.setAnimationsEnabled(true);
        QVERIFY(Backend(dir.path()).animationsEnabled());
    }

    void backendRemembersTheSource()
    {
        QTemporaryDir dir;
        {
            Backend backend(dir.path());
            backend.setSource("wordnet");
            QCOMPARE(backend.source(), QString("wordnet"));
            backend.setSource("nowhere");
            QCOMPARE(backend.source(), QString("wordnet"));
        }
        Backend reopened(dir.path());
        QCOMPARE(reopened.source(), QString("wordnet"));
    }

    void dictionaryChoicesSurviveWritesFromOtherWindows()
    {
        QTemporaryDir dir;
        write(dir.path() + "/state.json",
              R"({"source":"freedictionary","disabledDictionaries":["cambridge"]})");
        Backend first(dir.path());
        Backend second(dir.path());
        first.setDictionaryEnabled("freedictionary", false);
        second.setFontSizePercent(110);
        second.setDictionaryEnabled("wordnet", false);

        Backend reopened(dir.path());
        QCOMPARE(reopened.source(), QString("wiktionary"));
        const auto enabled = reopened.enabledSources();
        QCOMPARE(enabled.size(), 1);
        QCOMPARE(enabled.first().toMap().value("id").toString(), QString("wiktionary"));
        QTRY_COMPARE(second.enabledSources(), enabled);
        QTRY_COMPARE(first.enabledSources(), enabled);
    }

    void contextualLookupRequiresASimilarDictionaryDefinition()
    {
        const auto entry = [](const QString &partOfSpeech, const QString &definition) {
            return QVariantMap{{"partOfSpeech", partOfSpeech},
                               {"senses", QVariantList{QVariantMap{{"definition", definition}}}}};
        };
        QTemporaryDir dir;
        Backend backend(dir.path());
        const auto adverb = entry("adverb", "(idiomatic, informal) In addition, besides, also.");
        const auto noun = entry("noun", "A man who does a particular type of work.");
        const auto verb = entry("verb", "To staff or operate a place or station.");

        QCOMPARE(backend.closestContextEntry("to boot", {adverb}, "As well.", "I have Hatsume to boot."), adverb);
        QVERIFY(backend.closestContextEntry("man", {noun}, "Worked at or operated the counter.",
                                            "He manned the counter.").isEmpty());
        QCOMPARE(backend.closestContextEntry("man", {noun, verb}, "To staff or operate a station.",
                                             "He manned the counter."), verb);
    }

    void wordbookActivityKeepsEarlierEditDates()
    {
        QTemporaryDir dir;
        write(dir.path() + "/notebook.json",
              R"([{"word":"run","created":"2020-01-01T12:00:00","updated":"2020-01-02T12:00:00",
                   "senses":[{"partOfSpeech":"verb","definition":"Move quickly","sentences":["I run."]}]}])");
        Backend backend(dir.path());
        QVERIFY(backend.saveSentence("run", "verb", "Move quickly", "I run every day."));
        QVERIFY(backend.saveSentence("run", "verb", "Move quickly", "I run every morning."));

        Backend reopened(dir.path());
        const auto word = reopened.notebook().first().toMap();
        QCOMPARE(word.value("created").toString(), QString("2020-01-01T12:00:00"));
        QCOMPARE(word.value("activityDates").toStringList(),
                 (QStringList{"2020-01-02", QDate::currentDate().toString(Qt::ISODate)}));
    }

    void updateDownloadSourceDefaultsToGitHubAndPersists()
    {
        QTemporaryDir dir;
        Backend backend(dir.path());
        QVERIFY(!backend.preferUpdateMirror());
        backend.setPreferUpdateMirror(true);
        Backend reopened(dir.path());
        QVERIFY(reopened.preferUpdateMirror());
        reopened.setPreferUpdateMirror(false);
        QVERIFY(!backend.preferUpdateMirror());
    }

    void wordFamiliesSurviveWordEditsAndImports()
    {
        QTemporaryDir dir;
        Backend backend(dir.path());
        QVERIFY(backend.saveSentence("waddle", "verb", "To walk with short steps", "They waddle."));
        QVERIFY(backend.saveSentence("trudge", "verb", "To walk slowly", "We trudge."));
        QCOMPARE(backend.setWordFamily("waddle", " Walk ", true), QString("Walk"));
        QCOMPARE(backend.setWordFamily("trudge", "walk", true), QString("Walk"));
        QVERIFY(backend.setWordFamily("unknown", "Walk", true).isEmpty());
        QVERIFY(backend.saveSentence("waddle", "verb", "To walk with short steps", "I waddle too."));
        const auto backup = QUrl::fromLocalFile(dir.filePath("export.json"));
        QVERIFY(backend.exportNotebook(backup, backend.notebook()));

        Backend reopened(dir.path());
        for (const auto &entry : reopened.notebook())
            QCOMPARE(entry.toMap().value("families").toStringList(), QStringList{"Walk"});
        QCOMPARE(reopened.setWordFamily("waddle", "Motion", true), QString("Motion"));
        QVERIFY(reopened.importNotebook(backup));
        const auto categories = reopened.notebook().first().toMap().value("families").toStringList();
        QCOMPARE(categories, (QStringList{"Walk", "Motion"}));
        QVERIFY(!reopened.setWordFamily("waddle", "walk", false).isEmpty());
        QCOMPARE(reopened.notebook().first().toMap().value("families").toStringList(), QStringList{"Motion"});
    }

    void backendReadsHistory()
    {
        QTemporaryDir dir;
        write(dir.path() + "/state.json",
              R"({"source": "freedictionary", "history": ["apple", "run", "apple"]})");

        Backend backend(dir.path());
        QCOMPARE(backend.source(), QString("freedictionary"));
        QCOMPARE(backend.history(), QStringList({"apple", "run"}));

        backend.clearHistory();
        QVERIFY(backend.history().isEmpty());

        Backend reopened(dir.path());
        QVERIFY(reopened.history().isEmpty());
    }

    void notebookKeepsEncounterDateForLegacyEntriesAndExportsIt()
    {
        QTemporaryDir dir;
        QFile legacy(dir.filePath("notebook.json"));
        QVERIFY(legacy.open(QIODevice::WriteOnly));
        const QByteArray entry = R"([{"word":"willow","updated":"2025-01-01T12:00:00.000Z"}])";
        QCOMPARE(legacy.write(entry), entry.size());
        legacy.close();

        Backend backend(dir.path());
        QVERIFY(backend.renameNotebookWord("willow", "Willow"));
        QVERIFY(backend.saveSentence("Willow", "noun", "A tree", "A willow shaded the path."));
        QVERIFY(backend.saveSentence("amble", "verb", "Walk slowly", "We ambled home."));

        Backend reopened(dir.path());
        const auto first = reopened.notebook().at(0).toMap();
        QCOMPARE(first.value("created"), first.value("updated"));
        auto legacyEntry = reopened.notebook().at(1).toMap();
        QCOMPARE(legacyEntry.value("created").toString(), QString("2025-01-01T12:00:00.000Z"));
        QVERIFY(legacyEntry.value("created") != legacyEntry.value("updated"));

        legacyEntry["rarity"] = "Rare";
        const QVariantList entries{first, legacyEntry};
        QFile exported(dir.filePath("export.json"));
        QVERIFY(reopened.exportNotebook(QUrl::fromLocalFile(exported.fileName()), entries));
        QVERIFY(exported.open(QIODevice::ReadOnly));
        QCOMPARE(QJsonDocument::fromJson(exported.readAll()), QJsonDocument::fromVariant(entries));
        exported.close();

        QTemporaryDir restoredDir;
        Backend restored(restoredDir.path());
        const auto backup = QUrl::fromLocalFile(exported.fileName());
        QVERIFY(restored.importNotebook(backup));
        QCOMPARE(QJsonDocument::fromVariant(restored.notebook()), QJsonDocument::fromVariant(entries));
        QVERIFY(restored.saveSentence("willow", "noun", "A tree", "The willow grew."));
        QVERIFY(restored.importNotebook(backup));
        const auto willow = restored.notebook().constFirst().toMap();
        QCOMPARE(willow.value("senses").toList().constFirst().toMap().value("sentences").toStringList(),
                 QStringList({"A willow shaded the path.", "The willow grew."}));
        QCOMPARE(restored.notebook().size(), 2);
    }

    void notebookUsesDownloadedFrequencyAcrossRestarts()
    {
        QTemporaryDir dir;
        {
            Backend backend(dir.path());
            QVERIFY(backend.saveSentence("willow", "noun", "A tree", "A willow shaded the path."));
            QSettings downloaded(dir.filePath("notebook-frequency.ini"), QSettings::IniFormat);
            const QString group = QStringLiteral("en-2022-%1/").arg(backend.frequencyYear());
            downloaded.setValue(group + "willow", 0.000004);
            downloaded.setValue(group + "unattested", 0.0);
        }

        Backend reopened(dir.path());
        QCOMPARE(reopened.wordFrequency("Willow"), 0.000004);
        QVERIFY(!reopened.requestWordFrequency("Willow"));
        QVERIFY(!reopened.requestWordFrequency("unattested"));
    }

#ifdef Q_OS_LINUX
    void updateReportsDownloadedBytesAndVerificationFailure_data()
    {
        QTest::addColumn<bool>("useMirror");
        QTest::newRow("GitHub") << false;
        QTest::newRow("GH-Proxy") << true;
    }

    void updateReportsDownloadedBytesAndVerificationFailure()
    {
        if (QSysInfo::currentCpuArchitecture() != "x86_64")
            QSKIP("The Linux release package targets x86-64.");
        QFETCH(bool, useMirror);

        QTemporaryDir dir;
        const auto gh = dir.filePath("gh");
        const auto curl = dir.filePath("curl");
        write(gh, R"(#!/bin/sh
case "$*" in
    *releases/latest)
        echo '{"tag_name":"v99.0.0","assets":[{"id":42,"name":"lexicon-99.0.0-1-x86_64.pkg.tar.zst","size":1024,"digest":"sha256:0000000000000000000000000000000000000000000000000000000000000000"}]}'
        ;;
    *releases/assets/42)
        test ! -f "${0%/gh}/expect-mirror" || exit 1
        head -c 512 /dev/zero
        sleep 1
        head -c 512 /dev/zero
        ;;
    *) exit 1 ;;
esac
)");
        write(curl, "#!/bin/sh\n"
              "test \"$1\" = --disable || exit 1\n"
              "for url do :; done\n"
              "test \"$url\" = 'https://gh-proxy.com/https://github.com/Shichen-Ding/lexicon/"
              "releases/download/v99.0.0/lexicon-99.0.0-1-x86_64.pkg.tar.zst' || exit 1\n"
              "head -c 512 /dev/zero\n"
              "sleep 1\n"
              "head -c 512 /dev/zero\n");
        QVERIFY(QFile::setPermissions(gh, QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner));
        if (useMirror) {
            QVERIFY(QFile::setPermissions(curl, QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner));
            write(dir.filePath("expect-mirror"), "");
        }
        const auto originalPath = qgetenv("PATH");
        const auto originalVersion = QCoreApplication::applicationVersion();
        const auto restoreEnvironment = qScopeGuard([&] {
            qputenv("PATH", originalPath);
            QCoreApplication::setApplicationVersion(originalVersion);
        });
        QVERIFY(qputenv("PATH", QFile::encodeName(dir.path()) + ':' + originalPath));
        QCoreApplication::setApplicationVersion("0.1.8");

        Backend backend(dir.filePath("state"));
        QStringList stages;
        connect(&backend, &Backend::updateCheckChanged, this, [&] { stages.append(backend.updateStatus()); });
        backend.checkForUpdates(true);
        QTRY_VERIFY(backend.canInstallUpdate());
        backend.installUpdate(false, useMirror);
        QCOMPARE(backend.updateProgress(), 0.0);
        QTRY_COMPARE(backend.updateProgress(), 0.5);
        QVERIFY(backend.updateDetail().contains("512"));
        QTRY_VERIFY(!backend.installingUpdate());
        QVERIFY(stages.contains("Verifying the download…"));
        QCOMPARE(backend.updateProgress(), -1.0);
        QCOMPARE(backend.updateStatus(), QString("The update download could not be verified. Try again."));
    }

    void githubSyncFindsMiseInstallFromDesktopPath()
    {
        QTemporaryDir dir;
        QVERIFY(QDir(dir.path()).mkpath("mise/shims"));
        QVERIFY(QDir(dir.path()).mkpath("mise/installs/gh/global/gh_test_linux_amd64/bin"));
        const auto shim = dir.filePath("mise/shims/gh");
        const auto executable = dir.filePath("mise/installs/gh/global/gh_test_linux_amd64/bin/gh");
        write(shim, "#!/bin/sh\nexit 1\n");
        write(executable, "#!/bin/sh\n"
              "if [ \"$*\" = 'api --hostname github.com user' ]; then\n"
              "  echo '{\"login\":\"tester\",\"node_id\":\"account\"}'\n"
              "  exit 0\n"
              "fi\n"
              "exit 1\n");
        const auto permissions = QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner;
        QVERIFY(QFile::setPermissions(shim, permissions));
        QVERIFY(QFile::setPermissions(executable, permissions));

        const auto originalPath = qgetenv("PATH");
        const auto restorePath = qScopeGuard([&] { qputenv("PATH", originalPath); });
        QVERIFY(qputenv("PATH", QFile::encodeName(dir.filePath("mise/shims"))));
        Backend backend(dir.filePath("state"));
        backend.syncWithGitHub();
        QTRY_COMPARE(backend.githubSyncStatus(), QString("Could not open the private Lexicon repository."));
        QVERIFY(backend.githubSyncEnabled());
    }
#endif

    void githubSyncRestoresRemoteEditsAndProtectsConflicts()
    {
        QTemporaryDir cloud;
        QTemporaryDir firstDir;
        QTemporaryDir secondDir;
        QVERIFY(cloud.isValid() && firstDir.isValid() && secondDir.isValid());
        QFile gh(cloud.filePath("gh"));
        QVERIFY(gh.open(QIODevice::WriteOnly));
        QFile fixture(QFINDTESTDATA("fake-gh.sh"));
        QVERIFY(fixture.open(QIODevice::ReadOnly));
        const QByteArray script = fixture.readAll();
        QCOMPARE(gh.write(script), script.size());
        QVERIFY(gh.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner));
        gh.close();
        const auto originalPath = qgetenv("PATH");
        const auto restorePath = qScopeGuard([&] { qputenv("PATH", originalPath); });
        QVERIFY(qputenv("PATH", QFile::encodeName(cloud.path()) + ':' + originalPath));

        const QString synced = "Notebook synced with GitHub.";
        Backend first(firstDir.path());
        first.search("of the hour");
        QCOMPARE(first.history(), QStringList{"of the hour"});
        QVERIFY(first.saveSentence("willow", "noun", "A tree", "The willow grew."));
        QVERIFY(first.saveSentence("birch", "noun", "A tree", "The birch grew."));
        first.syncWithGitHub();
        QTRY_COMPARE(first.githubLoginCode(), QString("TEST-1234"));
        QVERIFY(first.githubLoginActive());
        QCOMPARE(first.githubLoginUrl(), QString("https://github.com/login/device"));
        first.cancelGitHubSignIn();
        QTRY_VERIFY(!first.githubSyncBusy());
        QVERIFY(first.githubLoginCode().isEmpty());

        QFile clipboardMode(cloud.filePath("clipboard-mode"));
        QVERIFY(clipboardMode.open(QIODevice::WriteOnly));
        clipboardMode.close();
        first.syncWithGitHub();
        QTRY_COMPARE(first.githubLoginCode(), QString("TEST-5678"));
        QCOMPARE(first.githubLoginUrl(), QString("https://github.com/login/device"));
        QFile approval(cloud.filePath("approved"));
        QVERIFY(approval.open(QIODevice::WriteOnly));
        approval.close();
        QTRY_COMPARE(first.githubSyncStatus(), synced);

        QFile legacyState(secondDir.filePath("state.json"));
        QVERIFY(legacyState.open(QIODevice::WriteOnly));
        QVERIFY(legacyState.write(R"({"history":["legacy lookup"]})") > 0);
        legacyState.close();
        Backend second(secondDir.path());
        second.syncWithGitHub();
        QTRY_COMPARE(second.githubSyncStatus(), synced);
        QCOMPARE(second.notebook().size(), 2);
        QCOMPARE(second.history(), (QStringList{"of the hour", "legacy lookup"}));

        QVERIFY(first.saveSentence("willow", "noun", "A tree", "Local willow."));
        QVERIFY(first.saveSentence("birch", "noun", "A tree", "Local birch."));
        QVERIFY(second.deleteNotebookWord("willow"));
        QVERIFY(second.deleteNotebookWord("birch"));
        first.clearHistory();
        first.syncWithGitHub();
        QTRY_COMPARE(first.githubSyncStatus(), synced);

        second.syncWithGitHub();
        QTRY_COMPARE(second.githubSyncConflict(), QString("birch"));
        QVERIFY(second.notebook().isEmpty());
        QVERIFY(second.history().isEmpty());

        second.search("of the hour");
        QTRY_VERIFY(!second.githubSyncBusy());
        // A lookup schedules an automatic sync even while a notebook conflict is open.
        QTRY_VERIFY_WITH_TIMEOUT([&] {
            QFile remoteHistory(cloud.filePath("recent-lookups.json"));
            if (!remoteHistory.open(QIODevice::ReadOnly))
                return false;
            const auto payload = QJsonDocument::fromJson(remoteHistory.readAll()).object();
            const auto data = QByteArray::fromBase64(payload.value("content").toString().toLatin1());
            return QJsonDocument::fromJson(data).object().value("lookups").toObject().contains("of the hour");
        }(), 5000);
        QTRY_VERIFY(!second.githubSyncBusy());
        QCOMPARE(second.githubSyncConflict(), QString("birch"));
        second.resolveGitHubConflict(false);
        QTRY_COMPARE(second.githubSyncConflict(), QString("willow"));
        second.resolveGitHubConflict(true);
        QTRY_COMPARE(second.githubSyncStatus(), synced);
        QCOMPARE(second.notebook().size(), 1);
        QCOMPARE(second.notebook().first().toMap().value("word").toString(), QString("birch"));

        second.clearHistory();
        second.syncWithGitHub();
        QTRY_COMPARE(second.githubSyncStatus(), synced);

        Backend reopened(firstDir.path());
        QTRY_COMPARE(reopened.githubSyncStatus(), synced);
        QVERIFY(reopened.history().isEmpty());
        QCOMPARE(reopened.notebook(), second.notebook());
        reopened.disconnectGitHub();
        QVERIFY(!reopened.githubSyncEnabled());
        Backend disconnected(firstDir.path());
        QVERIFY(!disconnected.githubSyncEnabled());
        QCOMPARE(disconnected.notebook(), second.notebook());

        QFile repo(cloud.filePath("repository"));
        QVERIFY(repo.open(QIODevice::WriteOnly | QIODevice::Truncate));
        QVERIFY(repo.write(R"({"full_name":"tester/lexicon-notebook","node_id":"repo","private":false})") > 0);
        repo.close();
        disconnected.syncWithGitHub();
        QTRY_COMPARE(disconnected.githubSyncStatus(),
                     QString("Sync needs the original private repository tester/lexicon-notebook."));
        QCOMPARE(disconnected.notebook(), second.notebook());
    }

    void notebookMergesSavesFromTwoWindows()
    {
        QTemporaryDir dir;
        Backend first(dir.path());
        Backend second(dir.path());
        QVERIFY(first.saveSentence("willow", "", "A tree", "A willow shaded the path."));
        QVERIFY(second.saveSentence("amble", "", "Walk slowly", "We ambled home."));
        Backend reopened(dir.path());
        QCOMPARE(reopened.notebook().size(), 2);
    }

    void notebookRenamesAndDeletesWordsAcrossWindows()
    {
        QTemporaryDir dir;
        Backend first(dir.path());
        QVERIFY(first.saveSentence("bank", "noun", "A river edge", "We sat on the bank."));
        Backend second(dir.path());
        QVERIFY(first.saveSentence("bank", "noun", "A financial institution", "The bank was closed."));
        const Backend saved(dir.path());
        const auto senses = saved.notebook().constFirst().toMap().value("senses");
        QVERIFY(first.saveSentence("willow", "", "A tree", "A willow shaded the path."));

        QVERIFY(!second.renameNotebookWord("bank", " WILLOW "));
        QVERIFY(!second.renameNotebookWord("bank", "   "));
        QVERIFY(second.renameNotebookWord("bank", "Bank"));
        QCOMPARE(second.notebook().constFirst().toMap().value("word").toString(), QString("Bank"));
        QVERIFY(second.renameNotebookWord("Bank", " River   bank "));

        Backend renamed(dir.path());
        QCOMPARE(renamed.notebook().size(), 2);
        const auto entry = renamed.notebook().constFirst().toMap();
        QCOMPARE(entry.value("word").toString(), QString("River bank"));
        QCOMPARE(entry.value("senses"), senses);

        QVERIFY(second.deleteNotebookWord("RIVER BANK"));
        QCOMPARE(second.notebook().size(), 1);
        Backend reopened(dir.path());
        QCOMPARE(reopened.notebook().size(), 1);
        QCOMPARE(reopened.notebook().constFirst().toMap().value("word").toString(), QString("willow"));
    }

    void builtInPhraseOpensAsADefinition()
    {
        QTemporaryDir dir;
        Backend backend(dir.path());
        backend.search("Of  the hour", "wiktionary");

        QCOMPARE(backend.status(), QString("found"));
        QCOMPARE(backend.entries().size(), 1);
        const auto entry = backend.entries().first().toMap();
        QCOMPARE(entry.value("partOfSpeech").toString(), QString("phrase"));
        const auto senses = entry.value("senses").toList();
        QCOMPARE(senses.size(), 1);
        QVERIFY(!senses.first().toMap().value("definition").toString().isEmpty());
    }

    void emptySearchResetsTheResult()
    {
        QTemporaryDir dir;
        Backend backend(dir.path());
        backend.search("   ");
        QCOMPARE(backend.status(), QString("idle"));
        QVERIFY(backend.entries().isEmpty());
    }

    void notebookKeepsSentencesByMeaningAcrossRestarts()
    {
        QTemporaryDir dir;
        Backend backend(dir.path());
        QVERIFY(backend.saveSentence("bank", "noun", "A river edge", "We sat on the bank."));
        QVERIFY(backend.saveSentence("Bank", "noun", "A financial institution", "The bank was closed."));
        QVERIFY(backend.saveSentence("willow", "", "A kind of tree", "A willow shaded the path."));
        QCOMPARE(backend.notebook().first().toMap().value("word").toString(), QString("willow"));

        Backend reopened(dir.path());
        QVERIFY(reopened.saveSentence("bank", "noun", "A river edge", "The bank was muddy."));
        QVERIFY(reopened.saveSentence("bank", "noun", "A river edge", "The bank was muddy."));
        QCOMPARE(reopened.notebook().size(), 2);
        const auto bank = reopened.notebook().first().toMap();
        QCOMPARE(bank.value("word").toString(), QString("bank"));
        const auto senses = bank.value("senses").toList();
        QCOMPARE(senses.size(), 2);
        QCOMPARE(senses.at(0).toMap().value("sentences").toStringList(),
                 QStringList({"We sat on the bank.", "The bank was muddy."}));
        QCOMPARE(senses.at(1).toMap().value("sentences").toStringList(),
                 QStringList({"The bank was closed."}));
        QVERIFY(reopened.history().isEmpty());
    }

    void revisedSentenceKeepsItsPositionAndDictionary()
    {
        QTemporaryDir dir;
        Backend backend(dir.path());
        const QString definition = "Inactive but able to become active.";
        QVERIFY(backend.saveSentence("dormant", "adjective", definition,
                                     "It was dormant.", "cambridge"));
        QVERIFY(backend.saveSentence("dormant", "adjective", definition, "It stayed dormant."));
        const auto created = backend.notebook().first().toMap().value("created");

        Backend second(dir.path());
        QVERIFY(second.reviseSentence("Dormant", "adjective", definition,
                                       "It was dormant.", "  The volcano was dormant.  "));
        QVERIFY(!backend.reviseSentence("dormant", "adjective", definition,
                                        "It was dormant.", "A stale edit."));
        QVERIFY(!backend.reviseSentence("dormant", "adjective", definition,
                                        "It stayed dormant.", "The volcano was dormant."));

        Backend reopened(dir.path());
        const auto entry = reopened.notebook().first().toMap();
        const auto sense = entry.value("senses").toList().first().toMap();
        QCOMPARE(entry.value("created"), created);
        QCOMPARE(sense.value("sentences").toStringList(),
                 QStringList({"The volcano was dormant.", "It stayed dormant."}));
        reopened.search("  DORMANT ");
        QCOMPARE(reopened.source(), QString("cambridge"));
        reopened.search("dormant", "wiktionary");
        QCOMPARE(reopened.source(), QString("wiktionary"));
    }

    void deletingLastSentenceRemovesOnlyItsMeaning()
    {
        QTemporaryDir dir;
        Backend first(dir.path());
        QVERIFY(first.saveSentence("bank", "noun", "A river edge", "We sat on the bank.", "cambridge"));
        Backend second(dir.path());
        QVERIFY(first.saveSentence("bank", "noun", "A river edge", "The bank was muddy."));
        QVERIFY(second.deleteSentence("Bank", "noun", "A river edge", "We sat on the bank."));
        auto entry = second.notebook().first().toMap();
        auto sense = entry.value("senses").toList().first().toMap();
        QCOMPARE(sense.value("sentences").toStringList(), QStringList({"The bank was muddy."}));
        QVERIFY(!first.reviseSentence("bank", "noun", "A river edge", "The bank was muddy.", " "));
        QVERIFY(first.saveSentence("bank", "noun", "A financial institution", "She went to the bank."));
        QVERIFY(second.deleteSentence("bank", "noun", "A river edge", "The bank was muddy."));

        Backend reopened(dir.path());
        QCOMPARE(reopened.notebook().size(), 1);
        entry = reopened.notebook().first().toMap();
        QCOMPARE(entry.value("source").toString(), QString("cambridge"));
        const auto senses = entry.value("senses").toList();
        QCOMPARE(senses.size(), 1);
        QCOMPARE(senses.first().toMap().value("definition").toString(), QString("A financial institution"));
        QVERIFY(reopened.deleteSentence("bank", "noun", "A financial institution", "She went to the bank."));
        QVERIFY(reopened.notebook().isEmpty());

        QFile legacy(dir.filePath("notebook.json"));
        QVERIFY(legacy.open(QIODevice::WriteOnly | QIODevice::Truncate));
        QVERIFY(legacy.write(R"([{"word":"bank","senses":[{"definition":"A river edge","partOfSpeech":"noun","sentences":[]}]}])") > 0);
        legacy.close();
        Backend oldData(dir.path());
        QVERIFY(oldData.notebook().isEmpty());
    }

    void writingRefinementSendsOnlyDraftAndHeadwords()
    {
        QTemporaryDir dir;
        QTcpServer server;
        QVERIFY(server.listen(QHostAddress::LocalHost));
        const QString endpoint = QStringLiteral("http://127.0.0.1:%1/v1/chat/completions").arg(server.serverPort());
        const QString draft = "It were cold.\n\nWe stayed inside.";
        const QString refined = "It was gelid.\n\nWe stayed inside.";
        const QString notes = "Changed ‘were’ to ‘was’ to agree with ‘it’.";
        Backend backend(dir.path());
        QVERIFY(backend.saveSentence("gelid", "adjective", "Very cold", "A private saved sentence."));
        backend.saveWritingDraft(draft);
        backend.saveWritingProvider(endpoint, "fixture-model");

        Backend reopened(dir.path());
        QCOMPARE(reopened.writingDraft(), draft);
        QCOMPARE(reopened.writingProvider().value("endpoint").toString(), endpoint);
        QCOMPARE(reopened.writingProvider().value("model").toString(), QString("fixture-model"));

        QSignalSpy finished(&backend, &Backend::writingRefined);
        backend.refineWriting(draft, endpoint, "fixture-model", "test-key",
                              {{"topic", "Should schools close on snow days?"}, {"question", "What is your argument?"}});
        QVERIFY(backend.refiningWriting());

        QTRY_VERIFY(server.hasPendingConnections());
        auto *socket = server.nextPendingConnection();
        QByteArray request;
        const auto readRequest = [&] {
            request += socket->readAll();
            const auto separator = request.indexOf("\r\n\r\n");
            return separator >= 0 && QJsonDocument::fromJson(request.mid(separator + 4)).isObject();
        };
        QTRY_VERIFY(readRequest());
        QVERIFY(request.startsWith("POST /v1/chat/completions "));
        QVERIFY(request.toLower().contains("authorization: bearer test-key"));
        QVERIFY(!request.contains("A private saved sentence."));

        const auto body = QJsonDocument::fromJson(request.mid(request.indexOf("\r\n\r\n") + 4)).object();
        QCOMPARE(body.value("model").toString(), QString("fixture-model"));
        const auto userMessage = body.value("messages").toArray().at(1).toObject();
        const auto input = QJsonDocument::fromJson(userMessage.value("content").toString().toUtf8()).object();
        QCOMPARE(input.value("draft").toString(), draft);
        QCOMPARE(input.value("wordbook").toArray(), QJsonArray{"gelid"});
        QCOMPARE(input.value("exercise").toObject().value("question").toString(), QString("What is your argument?"));

        const auto refinement = QJsonDocument(QJsonObject{{"revision", refined}, {"notes", notes}});
        const QString content = QString::fromUtf8(refinement.toJson(QJsonDocument::Compact));
        const QByteArray response = QJsonDocument(QJsonObject{
            {"choices", QJsonArray{QJsonObject{{"message", QJsonObject{{"content", content}}}}}}
        }).toJson(QJsonDocument::Compact);
        socket->write("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: "
                      + QByteArray::number(response.size()) + "\r\n\r\n" + response);
        QTRY_COMPARE(finished.size(), 1);
        QCOMPARE(finished.first(), QVariantList({draft, refined, notes, QString{}}));
        QVERIFY(!backend.refiningWriting());
        QCOMPARE(backend.writingDraft(), draft);
    }

    void writingExercisesSaveTitledDraftsAndReviewTheWholeEssay()
    {
        QTemporaryDir dir;
        QTcpServer server;
        QVERIFY(server.listen(QHostAddress::LocalHost));
        const QString endpoint = QStringLiteral("http://127.0.0.1:%1/v1/chat/completions").arg(server.serverPort());
        const auto respond = [](QTcpSocket *socket, const QJsonObject &result) {
            const QString content = QString::fromUtf8(QJsonDocument(result).toJson(QJsonDocument::Compact));
            const QByteArray response = QJsonDocument(QJsonObject{
                {"choices", QJsonArray{QJsonObject{{"message", QJsonObject{{"content", content}}}}}}
            }).toJson(QJsonDocument::Compact);
            socket->write("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nConnection: close\r\nContent-Length: "
                          + QByteArray::number(response.size()) + "\r\n\r\n" + response);
            socket->disconnectFromHost();
        };

        Backend backend(dir.path());
        backend.saveWritingDraft("A separate private free-writing draft.");
        QSignalSpy generated(&backend, &Backend::writingExerciseGenerated);
        backend.generateWritingExercise(endpoint, "fixture-model", {});
        QTRY_VERIFY(server.hasPendingConnections());
        auto *socket = server.nextPendingConnection();
        QByteArray request;
        const auto readRequest = [&] {
            request += socket->readAll();
            const auto separator = request.indexOf("\r\n\r\n");
            return separator >= 0 && QJsonDocument::fromJson(request.mid(separator + 4)).isObject();
        };
        QTRY_VERIFY(readRequest());
        QVERIFY(!request.contains("A separate private free-writing draft."));
        QVERIFY(request.contains("recent_topics"));

        const QString topic = "Should cities make public transit free?";
        respond(socket, {{"topic", topic}});
        QTRY_COMPARE(generated.size(), 1);
        QCOMPARE(generated.first().at(1).toString(), QString{});
        const auto exercise = generated.first().at(0).toMap();
        QCOMPARE(exercise.value("topic").toString(), topic);
        const QString id = exercise.value("id").toString();
        backend.saveExerciseSection(id, "introduction", "Free transit would widen access.");
        const QString title = backend.saveWritingExerciseDraft(id);
        QCOMPARE(title, QString("Exercise: ") + topic);

        QSignalSpy reviewed(&backend, &Backend::writingExerciseReviewed);
        backend.submitWritingExercise(id, endpoint, "fixture-model", {});
        QCOMPARE(reviewed.size(), 1);
        QVERIFY(!reviewed.takeFirst().at(2).toString().isEmpty());
        QVERIFY(!backend.refiningWriting());

        backend.saveExerciseSection(id, "argument", "It would reduce transport costs.");
        backend.saveExerciseSection(id, "perspective", "The policy might also reduce congestion.");
        backend.saveExerciseSection(id, "conclusion", "The policy would benefit commuters.");
        backend.submitWritingExercise(id, endpoint, "fixture-model", {});
        QTRY_VERIFY(server.hasPendingConnections());
        socket = server.nextPendingConnection();
        request.clear();
        QTRY_VERIFY(readRequest());
        QVERIFY(!request.contains("A separate private free-writing draft."));
        const auto body = QJsonDocument::fromJson(request.mid(request.indexOf("\r\n\r\n") + 4)).object();
        const auto userMessage = body.value("messages").toArray().at(1).toObject();
        const auto input = QJsonDocument::fromJson(userMessage.value("content").toString().toUtf8()).object();
        QCOMPARE(input.value("topic").toString(), topic);
        const auto sections = input.value("sections").toObject();
        QCOMPARE(sections.value("introduction").toString(), QString("Free transit would widen access."));
        QCOMPARE(sections.value("argument").toString(), QString("It would reduce transport costs."));
        QCOMPARE(sections.value("perspective").toString(), QString("The policy might also reduce congestion."));
        QCOMPARE(sections.value("counterargument").toString(), QString{});
        QCOMPARE(sections.value("conclusion").toString(), QString("The policy would benefit commuters."));

        respond(socket, {{"overview", "A clear position."}, {"improvements", "Add evidence about congestion."}});
        QTRY_COMPARE(reviewed.size(), 1);
        QCOMPARE(reviewed.first().at(2).toString(), QString{});
        Backend reopened(dir.path());
        QCOMPARE(reopened.writingExercises().size(), 1);
        const auto saved = reopened.writingExercises().first().toMap();
        QCOMPARE(saved.value("title").toString(), title);
        const auto review = saved.value("review").toMap();
        QVERIFY(review.value("submitted").toBool());
        QCOMPARE(review.value("overview").toString(), QString("A clear position."));
        QCOMPARE(review.value("improvements").toString(), QString("Add evidence about congestion."));
        reopened.saveExerciseSection(id, "conclusion", "A revised conclusion.");
        const auto earlierReview = reopened.writingExercises().first().toMap().value("review").toMap();
        QVERIFY(!earlierReview.value("submitted").toBool());
        QCOMPARE(earlierReview.value("overview"), review.value("overview"));
    }

    void automaticWordFormsOnlyQueueUncachedHeadwords()
    {
        QTemporaryDir dir;
        QSettings links(dir.filePath("notebook-links.ini"), QSettings::IniFormat);
        links.setValue("forms/coagulate", QStringList{"coagulating"});
        links.sync();

        QTcpServer proxy;
        QVERIFY(proxy.listen(QHostAddress::LocalHost));
        Backend backend(dir.path());
        auto *network = backend.findChild<QNetworkAccessManager *>();
        QVERIFY(network);
        network->setProxy(QNetworkProxy(QNetworkProxy::HttpProxy, "127.0.0.1", proxy.serverPort()));
        QSignalSpy scanning(&backend, &Backend::scanningWordFormsChanged);
        backend.enableAutomaticWordForms();
        QVERIFY(backend.saveSentence("coagulate", "verb", "To thicken", "The liquid was coagulating."));
        QCOMPARE(scanning.size(), 0);
        QCOMPARE(backend.savedWordForms("coagulate"), QStringList{"coagulating"});

        QVERIFY(backend.saveSentence("stir", "verb", "To mix", "She stirred it."));
        QCOMPARE(scanning.size(), 1);
        QCOMPARE(network->findChildren<QNetworkReply *>().size(), 1);
        QVERIFY(backend.saveSentence("stir", "verb", "To mix", "He stirred it."));
        QCOMPARE(network->findChildren<QNetworkReply *>().size(), 1);
        QVERIFY(backend.saveSentence("whisk", "verb", "To beat", "He whisked the eggs."));
        network->findChild<QNetworkReply *>()->abort();
        QTRY_VERIFY(network->findChild<QNetworkReply *>()
                    && network->findChild<QNetworkReply *>()->url().path().endsWith("/whisk"));
        network->findChild<QNetworkReply *>()->abort();
        QTRY_COMPARE(scanning.size(), 2);
    }

    void suggestionsReplaceAnInFlightRequest()
    {
        QTcpServer proxy;
        QVERIFY(proxy.listen(QHostAddress::LocalHost));
        QTemporaryDir dir;
        Backend backend(dir.path());
        auto *network = backend.findChild<QNetworkAccessManager *>();
        QVERIFY(network);
        network->setProxy(QNetworkProxy(QNetworkProxy::HttpProxy, "127.0.0.1", proxy.serverPort()));

        backend.updateSuggestions("ap");
        QTRY_VERIFY(proxy.hasPendingConnections());
        auto *firstReply = network->findChild<QNetworkReply *>();
        QVERIFY(firstReply);
        QVERIFY(firstReply->isRunning());
        const QPointer<QNetworkReply> original = firstReply;
        QSignalSpy finished(firstReply, &QNetworkReply::finished);

        backend.updateSuggestions("app");
        QTRY_COMPARE(finished.size(), 1);
        QTRY_VERIFY(original.isNull());
        auto *replacement = network->findChild<QNetworkReply *>();
        QVERIFY(replacement);
        QVERIFY(replacement->isRunning());
        const QPointer<QNetworkReply> pending = replacement;
        backend.clearSuggestions();
        QTRY_VERIFY(pending.isNull());
    }

    void themeFallsBack()
    {
        QTemporaryDir dir;
        Theme theme(dir.path());
        QCOMPARE(theme.accent(), QString("#FFD60A"));
        QCOMPARE(theme.accentForeground(), QString("black"));
    }

    void themeReadsAccent()
    {
        QTemporaryDir dir;
        QDir(dir.path()).mkpath("theme");
        QFile colors(dir.path() + "/theme/colors.toml");
        QVERIFY(colors.open(QIODevice::WriteOnly));
        colors.write("accent = \"#112233\"\n");
        colors.close();

        Theme theme(dir.path());
        QCOMPARE(theme.accent(), QString("#112233"));
        QCOMPARE(theme.accentForeground(), QString("white"));
    }

    void themeFollowsHyprlandRounding()
    {
        QTemporaryDir dir;
        const QString response = dir.filePath("response.json"), command = dir.filePath("hyprctl");
        auto writeFile = [](const QString &path, const QByteArray &data) {
            QFile file(path);
            return file.open(QIODevice::WriteOnly) && file.write(data) == data.size();
        };
        QVERIFY(writeFile(command, "#!/bin/sh\ncat '" + response.toUtf8() + "'\n"));
        QVERIFY(QFile::setPermissions(command, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner));
        QVERIFY(writeFile(response, "{\"int\":0}"));

        Theme theme(dir.path(), nullptr, command);
        QCOMPARE(theme.radius(), 0);
        QVERIFY(writeFile(response, "{\"int\":6}"));
        QTRY_COMPARE(theme.radius(), 6);
    }

    void translatorFallsBackToEnglish()
    {
        QTemporaryDir dir;
        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.language(), QString("en"));
        QVERIFY(translator.translate("Main", "Search").isNull());
    }

    void translatorFollowsTheLanguageFile()
    {
        QTemporaryDir dir;
        write(dir.path() + "/language", "pt-BR\n");
        write(dir.path() + "/pt.json", R"({"Search": "Pesquisar", "Quit": "Sair"})");
        write(dir.path() + "/pt-BR.json", R"({"Search": "Buscar"})");

        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.language(), QString("pt-BR"));
        QCOMPARE(translator.translate("Main", "Search"), QString("Buscar"));
        QCOMPARE(translator.translate("Main", "Quit"), QString("Sair"));
        QVERIFY(translator.translate("Main", "Recent").isNull());
    }

    void translatorSetsLayoutDirection()
    {
        QTemporaryDir dir;
        write(dir.path() + "/language", "ar\n");
        write(dir.path() + "/ar.json", R"({"Search": "بحث"})");

        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.language(), QString("ar"));
        QCOMPARE(QGuiApplication::layoutDirection(), Qt::RightToLeft);
    }

private:
    static void write(const QString &path, const QByteArray &contents)
    {
        QFile file(path);
        QVERIFY(file.open(QIODevice::WriteOnly));
        file.write(contents);
    }
};

QTEST_MAIN(LexiconTests)
#include "lexicon_tests.moc"
