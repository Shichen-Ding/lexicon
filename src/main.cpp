// lexicon — a small English dictionary that looks up one word at a time.

#include <QGuiApplication>
#include <QFont>
#include <QFontDatabase>
#include <QIcon>
#include <QMouseEvent>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QUrl>

#include "backend.h"
#include "theme.h"
#include "translator.h"

#ifndef LEXICON_VERSION
#define LEXICON_VERSION "0.1.11"
#endif

namespace {
class WindowInputObserver final : public QObject {
protected:
    bool eventFilter(QObject *window, QEvent *event) override
    {
        if (event->type() == QEvent::MouseButtonPress) {
            const auto *press = static_cast<QMouseEvent *>(event);
            if (press->button() == Qt::LeftButton)
                QMetaObject::invokeMethod(window, "dismissToolbarFocus",
                                          Q_ARG(QVariant, QVariant(press->position())));
        } else if (event->type() == QEvent::KeyPress || event->type() == QEvent::ShortcutOverride) {
            if (window->metaObject()->indexOfMethod("dismissNavigationTooltip()") >= 0)
                QMetaObject::invokeMethod(window, "dismissNavigationTooltip");
        }
        return false;
    }
};
}

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    app.setApplicationName("lexicon");
    app.setApplicationDisplayName("Lexicon");
    app.setApplicationVersion(LEXICON_VERSION);

    // Matches the window to lexicon.desktop, so the compositor (Wayland app_id)
    // and the launcher pick up the installed icon.
    app.setDesktopFileName("lexicon");
#ifdef Q_OS_WIN
    app.setWindowIcon(QIcon(":/icons/lexicon.svg"));
#else
    app.setWindowIcon(QIcon::fromTheme("lexicon"));
#endif

    const QString textFamily = app.font().family();
    QString countDigitFamily = textFamily;
#ifndef Q_OS_ANDROID
    const int counts = QFontDatabase::addApplicationFont(":/fonts/LexiconMonoDigits.ttf");
    const auto countFamilies = QFontDatabase::applicationFontFamilies(counts);
    if (!countFamilies.isEmpty())
        countDigitFamily = countFamilies.first();

    const int digits = QFontDatabase::addApplicationFont(":/fonts/LexiconMonoStandardDigits.ttf");
    const auto digitFamilies = QFontDatabase::applicationFontFamilies(digits);
    if (!digitFamilies.isEmpty()) {
        QFont font = app.font();
        font.setFamilies(digitFamilies + font.families());
        app.setFont(font);
    }
#endif

    QQuickStyle::setStyle("Material");

    // Installed before anything is translated, and every qsTr() binding is
    // re-evaluated when the Omarchy language changes.
    Translator translator;
    app.installTranslator(&translator);

    Theme theme;
    Backend backend;

    QQmlApplicationEngine engine;
    QObject::connect(&translator, &Translator::changed, &engine, &QQmlEngine::retranslate);
    engine.rootContext()->setContextProperty("translator", &translator);
    engine.rootContext()->setContextProperty("theme", &theme);
    engine.rootContext()->setContextProperty("lexiconTextFamily", textFamily);
    engine.rootContext()->setContextProperty("lexiconCountDigitFamily", countDigitFamily);
    engine.rootContext()->setContextProperty("backend", &backend);
#if defined(Q_OS_ANDROID) || defined(LEXICON_MOBILE)
    engine.load(QUrl("qrc:/Mobile.qml"));
#else
    engine.load(QUrl("qrc:/Main.qml"));
#endif
    if (engine.rootObjects().isEmpty())
        return 1;

    WindowInputObserver inputObserver;
    engine.rootObjects().constFirst()->installEventFilter(&inputObserver);
    return app.exec();
}
