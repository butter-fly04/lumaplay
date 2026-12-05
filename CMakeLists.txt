cmake_minimum_required(VERSION 3.21)
project(lumaplay VERSION 0.4.3 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(Qt6 6.6 REQUIRED COMPONENTS
    Core Gui Quick Qml OpenGL QuickControls2 QuickDialogs2 DBus)
qt_standard_project_setup(REQUIRES 6.6)

find_package(PkgConfig REQUIRED)
pkg_check_modules(MPV REQUIRED IMPORTED_TARGET mpv)

qt_add_executable(lumaplay src/main.cpp)

# The project keeps its QML files in qml/ for clarity. A QML module, however,
# needs its files directly below the module URI, so flatten their resource
# paths (otherwise Main.qml would live at Lumaplay/qml/Main.qml).
set(LUMAPLAY_QML_FILES
    qml/Main.qml
    qml/TitleBar.qml
    qml/ControlBar.qml
    qml/SeekBar.qml
    qml/IconButton.qml
    qml/TextButton.qml
    qml/VolumeSlider.qml
    qml/Osd.qml
    qml/PlaylistPanel.qml
    qml/PlaylistTabDialog.qml
    qml/MainMenu.qml
    qml/AppMenu.qml
    qml/AudioMenu.qml
    qml/SubtitleMenu.qml
    qml/SettingsDialog.qml
    qml/ControlPanel.qml
    qml/PanelCheck.qml
    qml/HotkeysDialog.qml
    qml/ResizeHandles.qml
    qml/Theme.qml
    qml/Util.js
)
foreach(qml_file IN LISTS LUMAPLAY_QML_FILES)
    get_filename_component(qml_name "${qml_file}" NAME)
    set_source_files_properties("${qml_file}" PROPERTIES QT_RESOURCE_ALIAS "${qml_name}")
endforeach()
set_source_files_properties(qml/Theme.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)

file(GLOB LUMAPLAY_ICONS CONFIGURE_DEPENDS resources/icons/*.svg)
foreach(icon IN LISTS LUMAPLAY_ICONS)
    get_filename_component(icon_name "${icon}" NAME)
    set_source_files_properties("${icon}" PROPERTIES QT_RESOURCE_ALIAS "icons/${icon_name}")
endforeach()

qt_add_qml_module(lumaplay
    URI Lumaplay
    QML_FILES
        ${LUMAPLAY_QML_FILES}
    RESOURCES
        ${LUMAPLAY_ICONS}
    SOURCES
        src/mpvobject.h
        src/mpvobject.cpp
        src/portalfiledialog.h
        src/portalfiledialog.cpp
        src/playlisttools.h
        src/playlisttools.cpp
)

# The generated QML type registration includes <mpvobject.h> by name.
target_include_directories(lumaplay PRIVATE src)

target_link_libraries(lumaplay PRIVATE
    Qt6::Core Qt6::Gui Qt6::Quick Qt6::Qml Qt6::OpenGL
    Qt6::QuickControls2 Qt6::QuickDialogs2 Qt6::DBus
    PkgConfig::MPV
)

target_compile_definitions(lumaplay PRIVATE
    LUMAPLAY_SOURCE_DIR="${CMAKE_CURRENT_SOURCE_DIR}"
    LUMAPLAY_DATA_DIR="${CMAKE_INSTALL_PREFIX}/share/lumaplay"
)

include(GNUInstallDirs)
install(TARGETS lumaplay RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES mpv/mpv.conf DESTINATION ${CMAKE_INSTALL_DATADIR}/lumaplay/mpv)
install(FILES resources/org.lumaplay.Lumaplay.desktop
        DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
install(FILES resources/icons/org.lumaplay.Lumaplay.svg
        DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/scalable/apps)
install(FILES resources/org.lumaplay.Lumaplay.metainfo.xml
        DESTINATION ${CMAKE_INSTALL_DATADIR}/metainfo)
install(FILES LICENSE
        DESTINATION ${CMAKE_INSTALL_DATADIR}/licenses/lumaplay)
