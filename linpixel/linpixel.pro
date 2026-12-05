TEMPLATE = app
TARGET = linpixel
QT += core gui widgets quick qml quickcontrols2 dbus network svg multimedia
CONFIG += c++20 release
CONFIG -= debug_and_release

DESTDIR = $$PWD/build
OBJECTS_DIR = $$PWD/build/obj
MOC_DIR = $$PWD/build/moc
RCC_DIR = $$PWD/build/rcc

INCLUDEPATH += \
    /usr/include/KF6/KGlobalAccel \
    /usr/include/KF6/KWindowSystem \
    /usr/include/KF6/KGuiAddons \
    /usr/include/KF6/KF6PulseAudioQt \
    /usr/include/LayerShellQt

# libdbus include paths differ between distros: ask pkg-config.
CONFIG += link_pkgconfig
PKGCONFIG += dbus-1

LIBS += -lKF6GlobalAccel -lKF6WindowSystem -lKF6GuiAddons -lKF6PulseAudioQt \
        -lLayerShellQtInterface

HEADERS += $$files(src/*.h)
SOURCES += $$files(src/*.cpp)
RESOURCES += linpixel.qrc

# Install prefix: ~/.local by default (no root needed). Packages build with
#   qmake6 PREFIX=/usr && make && make install INSTALL_ROOT="$pkgdir"
isEmpty(PREFIX): PREFIX = $$(HOME)/.local

target.path = $$PREFIX/bin
INSTALLS += target

desktop.files = linpixel.desktop
desktop.path = $$PREFIX/share/applications
icon.files = assets/linpixel.svg
icon.path = $$PREFIX/share/icons/hicolor/scalable/apps
INSTALLS += desktop icon

# Invisible panel widget that keeps KDE's clipboard (Klipper, Super+V) running without the tray icon.
plasmoid.files = plasma/io.linpixel.clipboardhost
plasmoid.path = $$PREFIX/share/plasma/plasmoids
INSTALLS += plasmoid

license.files = LICENSE
license.path = $$PREFIX/share/licenses/linpixel
INSTALLS += license
