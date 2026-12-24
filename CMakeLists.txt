cmake_minimum_required(VERSION 3.16)
project(Hulalisys VERSION 1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(Qt6 6.4 REQUIRED COMPONENTS Quick Network WebSockets)
qt_standard_project_setup()

qt_add_executable(hulalisys
    main.cpp
    app.h app.cpp
    engine.h engine.cpp
    indicators.h indicators.cpp
    sessions.h sessions.cpp
)

# Lahat ng file ay nasa iisang folder, kaya "qrc:/Hulalisys/Main.qml" na agad ang path
qt_add_qml_module(hulalisys
    URI Hulalisys
    VERSION 1.0
    RESOURCE_PREFIX /
    QML_FILES Main.qml
)

target_link_libraries(hulalisys PRIVATE Qt6::Quick Qt6::Network Qt6::WebSockets)

# Para sa Android lang ito, walang epekto sa desktop build
if(ANDROID)
    # Sariling AndroidManifest.xml para walang storage permission. Kinokopya sa build folder
    # para manatiling iisang folder lang ang project
    configure_file(AndroidManifest.xml ${CMAKE_CURRENT_BINARY_DIR}/android-src/AndroidManifest.xml COPYONLY)

    # Icon ng app. Palitan lang ang icon.png kapag gusto mong baguhin (parisukat, 1024x1024).
    # Pinaliit nang kaunti ang larawan dahil pinuputol ng phone ang gilid ng icon
    configure_file(icon.png ${CMAKE_CURRENT_BINARY_DIR}/android-src/res/drawable-nodpi/icon_image.png COPYONLY)
    file(CONFIGURE OUTPUT ${CMAKE_CURRENT_BINARY_DIR}/android-src/res/mipmap-anydpi-v26/app_icon.xml CONTENT
[[<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@android:color/white" />
    <foreground>
        <inset android:drawable="@drawable/icon_image" android:inset="16.7%" />
    </foreground>
</adaptive-icon>
]])

    set_target_properties(hulalisys PROPERTIES
        QT_ANDROID_APP_NAME "Hulalisys"
        QT_ANDROID_APP_ICON "@mipmap/app_icon"
        QT_ANDROID_PACKAGE_NAME "com.hulalisys.app"
        QT_ANDROID_VERSION_NAME "1.0"
        QT_ANDROID_VERSION_CODE 1
        QT_ANDROID_TARGET_SDK_VERSION 35
        QT_ANDROID_PACKAGE_SOURCE_DIR ${CMAKE_CURRENT_BINARY_DIR}/android-src
    )

    # Walang sariling OpenSSL ang Android, kaya hindi gagana ang https at wss ng Bybit
    # kung hindi natin isasama itong libssl/libcrypto galing KDAB
    include(FetchContent)
    FetchContent_Declare(android_openssl
        DOWNLOAD_EXTRACT_TIMESTAMP true
        URL https://github.com/KDAB/android_openssl/archive/refs/heads/master.zip
    )
    FetchContent_MakeAvailable(android_openssl)
    include(${android_openssl_SOURCE_DIR}/android_openssl.cmake)
    add_android_openssl_libraries(hulalisys)
endif()
