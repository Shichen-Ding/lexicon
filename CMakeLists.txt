cmake_minimum_required(VERSION 3.22)
project(Lexicon VERSION 0.1.10 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

find_package(Qt6 6.10 REQUIRED COMPONENTS Gui Qml Quick QuickControls2 Network Svg)
qt_add_executable(Lexicon MANUAL_FINALIZATION
    src/main.cpp
    src/backend.cpp
    src/backend.h
    src/dictionary.cpp
    src/githubsync.cpp
    src/theme.cpp
    src/theme.h
    src/translator.cpp
    src/translator.h
    src/resources.qrc
)
target_link_libraries(Lexicon PRIVATE Qt6::Gui Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::Network Qt6::Svg)
target_compile_definitions(Lexicon PRIVATE LEXICON_MOBILE LEXICON_VERSION="${PROJECT_VERSION}")

if(ANDROID)
    include(FetchContent)
    FetchContent_Declare(android_openssl
        URL https://github.com/KDAB/android_openssl/archive/b71f1470962019bd89534a2919f5925f93bc5779.tar.gz
        DOWNLOAD_EXTRACT_TIMESTAMP TRUE
    )
    FetchContent_MakeAvailable(android_openssl)
    foreach(abi IN ITEMS arm64-v8a armeabi-v7a x86 x86_64)
        set_property(TARGET Lexicon APPEND PROPERTY QT_ANDROID_EXTRA_LIBS
            "${android_openssl_SOURCE_DIR}/ssl_3/${abi}/libcrypto_3.so"
            "${android_openssl_SOURCE_DIR}/ssl_3/${abi}/libssl_3.so"
        )
    endforeach()
    set_target_properties(Lexicon PROPERTIES
        QT_ANDROID_PACKAGE_NAME io.github.shichen_ding.lexicon
        QT_ANDROID_APP_NAME Lexicon
        QT_ANDROID_APP_ICON "@drawable/lexicon"
        QT_ANDROID_PACKAGE_SOURCE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/android"
        QT_ANDROID_VERSION_NAME "${PROJECT_VERSION}"
        QT_ANDROID_VERSION_CODE 110
        QT_ANDROID_MIN_SDK_VERSION 28
        QT_ANDROID_TARGET_SDK_VERSION 35
        QT_ANDROID_SDK_BUILD_TOOLS_REVISION 35.0.0
        QT_QML_ROOT_PATH "${CMAKE_CURRENT_SOURCE_DIR}/src"
    )
endif()

qt_finalize_target(Lexicon)
