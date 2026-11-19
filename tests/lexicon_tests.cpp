#include <QDir>
#include <QFile>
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
        QCOMPARE(sources.size(), 3);
        QStringList ids;
        for (const auto &source : sources) {
            QVERIFY(!source.id.isEmpty());
            QVERIFY(!source.name.isEmpty());
            ids << source.id;
        }
        ids.removeDuplicates();
        QCOMPARE(ids.size(), 3);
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
        QCOMPARE(backend.sources().size(), 3);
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

    void emptySearchResetsTheResult()
    {
        QTemporaryDir dir;
        Backend backend(dir.path());
        backend.search("   ");
        QCOMPARE(backend.status(), QString("idle"));
        QVERIFY(backend.entries().isEmpty());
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
