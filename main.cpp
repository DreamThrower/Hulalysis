// main.cpp — Hulalisys: "Hula na parang Analysis"
#include "app.h"

#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    QGuiApplication::setOrganizationName("Hulalisys");
    QGuiApplication::setApplicationName("Hulalisys");   // dito naka-save ang napiling coins (QSettings)

    HulaApp hula;
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty("hula", &hula);
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app,
                     [] { QCoreApplication::exit(-1); }, Qt::QueuedConnection);
    engine.load(QUrl(QStringLiteral("qrc:/Hulalisys/Main.qml")));
    return app.exec();
}
