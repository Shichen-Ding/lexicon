QT += core gui quick quickcontrols2 network testlib
CONFIG += c++17 testcase
TARGET = lexicon_tests
TEMPLATE = app

INCLUDEPATH += ../src

HEADERS += ../src/backend.h ../src/dictionary.h ../src/theme.h ../src/translator.h
SOURCES += lexicon_tests.cpp ../src/backend.cpp ../src/dictionary.cpp ../src/theme.cpp ../src/translator.cpp
