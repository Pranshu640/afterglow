cmake_minimum_required(VERSION 3.21)
file(STRINGS ${CMAKE_CURRENT_SOURCE_DIR}/../VERSION AFTERGLOW_VERSION LIMIT_COUNT 1)
project(afterglow VERSION ${AFTERGLOW_VERSION} LANGUAGES CXX)

option(AFTERGLOW_QA "Build the recorder that renders the interface frame by frame" OFF)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_AUTOMOC ON)
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()

find_package(Qt6 6.4 REQUIRED COMPONENTS Core Gui Widgets Network DBus Qml Quick QuickControls2 Svg ShaderTools)
if(COMMAND qt_policy)
  qt_policy(SET QTP0001 OLD)
endif()
find_package(PkgConfig REQUIRED)
pkg_check_modules(PULSE REQUIRED IMPORTED_TARGET libpulse)
pkg_check_modules(XCB IMPORTED_TARGET xcb)

add_library(core STATIC src/core/text.cpp src/core/track.cpp src/core/score.cpp src/core/follow.cpp)
target_include_directories(core PUBLIC src)
target_link_libraries(core PUBLIC Qt6::Core)

file(GLOB ICONS RELATIVE ${CMAKE_CURRENT_SOURCE_DIR} CONFIGURE_DEPENDS assets/icons/*.svg)
file(GLOB FONTS RELATIVE ${CMAKE_CURRENT_SOURCE_DIR} CONFIGURE_DEPENDS assets/fonts/*.otf)
file(GLOB QML RELATIVE ${CMAKE_CURRENT_SOURCE_DIR} CONFIGURE_DEPENDS qml/*.qml)

add_executable(afterglow
  src/main.cpp src/app.h src/player.cpp src/player.h src/mpris.cpp src/mpris.h src/library.cpp src/library.h
  src/mood.cpp src/mood.h src/sound.cpp src/sound.h src/rhythm.h src/follower.h
  src/ui/canvas.cpp src/ui/canvas.h src/ui/wordart.cpp src/ui/wordart.h src/ui/stage.cpp src/ui/stage.h
  src/ui/flow.cpp src/ui/flow.h src/ui/scenery.cpp src/ui/scenery.h)
target_compile_definitions(afterglow PRIVATE AFTERGLOW_VERSION="${AFTERGLOW_VERSION}" QT_NO_CAST_TO_ASCII)
target_compile_options(afterglow PRIVATE -Wall -Wextra -Wno-unused-parameter)
target_link_libraries(afterglow PRIVATE core Qt6::Gui Qt6::Widgets Qt6::Network Qt6::DBus Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::Svg PkgConfig::PULSE)
if(XCB_FOUND)
  target_link_libraries(afterglow PRIVATE PkgConfig::XCB)
  target_compile_definitions(afterglow PRIVATE HAVE_XCB)
endif()
if(AFTERGLOW_QA)
  target_sources(afterglow PRIVATE tests/record.cpp tests/record.h)
  target_compile_definitions(afterglow PRIVATE AFTERGLOW_QA)
endif()
qt_add_shaders(afterglow shaders BATCHABLE PRECOMPILE OPTIMIZED PREFIX "/" FILES shaders/ink.vert shaders/ink.frag)
qt_add_resources(afterglow interface PREFIX "/" FILES ${QML} ${ICONS} ${FONTS} assets/afterglow.png)
qt_add_resources(afterglow cover PREFIX "/assets" BASE ../Assets FILES ../Assets/Dusk.jpg)

include(GNUInstallDirs)
install(TARGETS afterglow RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES packaging/io.github.pranshu640.afterglow.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
install(FILES packaging/io.github.pranshu640.afterglow.metainfo.xml DESTINATION ${CMAKE_INSTALL_DATADIR}/metainfo)
install(FILES assets/afterglow.png DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/256x256/apps RENAME io.github.pranshu640.afterglow.png)
install(FILES ../LICENSE DESTINATION ${CMAKE_INSTALL_DATADIR}/doc/afterglow)
install(FILES assets/fonts/Inter-LICENSE.txt assets/fonts/SourceSerif-LICENSE.md DESTINATION ${CMAKE_INSTALL_DATADIR}/doc/afterglow)
install(FILES assets/icons/LICENSE DESTINATION ${CMAKE_INSTALL_DATADIR}/doc/afterglow RENAME Phosphor-LICENSE.txt)

enable_testing()
add_executable(checks tests/checks.cpp)
target_link_libraries(checks PRIVATE core)
add_test(NAME checks COMMAND checks)
