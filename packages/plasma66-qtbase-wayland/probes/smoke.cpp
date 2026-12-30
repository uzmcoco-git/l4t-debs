#include <QGuiApplication>
#include <QImage>
#include <QPainter>
#include <QString>
#include <QtWaylandClient/private/qwaylanddisplay_p.h>
#include <dlfcn.h>
#include <iostream>
int main(int argc, char **argv) {
    if (argc != 2) return 1;
    const QString expected = QString::fromLocal8Bit(argv[1]);
    QGuiApplication app(argc, argv);
    if (QString::fromLatin1(qVersion()) != "6.10.3") return 2;
    if (QGuiApplication::platformName() != expected) {
        std::cerr << "Unexpected QPA: " << QGuiApplication::platformName().toStdString() << "\n";
        return 3;
    }
    void *wl=dlopen("/opt/switch-plasma6/qt-6.10.3/lib/libQt6WaylandClient.so.6",RTLD_NOW|RTLD_LOCAL);
    if (!wl) { std::cerr << dlerror() << "\n";return 4; }
    QImage im(8,8,QImage::Format_ARGB32);
    im.fill(Qt::transparent);
    QPainter p(&im);p.fillRect(im.rect(),Qt::red);p.end();
    if(im.pixelColor(4,4)!=QColor(Qt::red)) return 5;
    std::cout << "Qt 6.10.3 QPA " << expected.toStdString()
              << "; public/private WaylandClient SDK and library load passed\n";
    dlclose(wl);
    return 0;
}
