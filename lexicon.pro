QT += core gui qml quick quickcontrols2 network

CONFIG += c++17 release
TARGET = lexicon
TEMPLATE = app

HEADERS += \
    src/backend.h \
    src/dictionary.h \
    src/theme.h \
    src/translator.h

SOURCES += \
    src/main.cpp \
    src/backend.cpp \
    src/githubsync.cpp \
    src/dictionary.cpp \
    src/theme.cpp \
    src/translator.cpp

RESOURCES += src/resources.qrc

win32 {
    RC_ICONS = $$PWD/src/icons/lexicon.ico
    LIBS += -ladvapi32
    msvc: QMAKE_CXXFLAGS += /utf-8
}
