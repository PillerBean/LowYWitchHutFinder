#include <QDebug>
#include <QGuiApplication>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QTimer>

#include <cstdio>

#ifdef _WIN32
#include <windows.h>
#endif

#include "core/model/types.h"
#include "ui/i18n.h"
#include "ui/qml_bridge.h"

int main(int argc, char** argv) {
    QGuiApplication app(argc, argv);
    QCoreApplication::setOrganizationName(QStringLiteral("PillerBean"));
    QCoreApplication::setApplicationName(QStringLiteral("WitchFinder"));
    QCoreApplication::setApplicationVersion(QString::fromUtf8(witchfinder::kAppVersion));

    // SlimeFinder's QML UI uses the Basic style with heavily customised controls.
    QQuickStyle::setStyle(QStringLiteral("Basic"));

    witchfinder::I18n::instance().initialize();
    witchfinder::QmlBridge bridge;

    // Developer/QA hooks (all optional): set initial seed/page/overlay/state so
    // screenshots and smoke tests can be driven reproducibly.
    if (qEnvironmentVariableIsSet("WITCHFINDER_DARK")) {
        bridge.setDark(qEnvironmentVariableIntValue("WITCHFINDER_DARK") != 0);
    }
    if (qEnvironmentVariableIsSet("WITCHFINDER_LOCALE")) {
        bridge.setLocale(qEnvironmentVariable("WITCHFINDER_LOCALE"));
    }
    if (qEnvironmentVariableIsSet("WITCHFINDER_PLATFORM")) {
        bridge.setPlatform(qEnvironmentVariableIntValue("WITCHFINDER_PLATFORM"));
    }
    if (qEnvironmentVariableIsSet("WITCHFINDER_MODE")) {
        bridge.setMode(qEnvironmentVariableIntValue("WITCHFINDER_MODE"));
    }
    if (qEnvironmentVariableIsSet("WITCHFINDER_SEED")) {
        bridge.setSeed(qEnvironmentVariable("WITCHFINDER_SEED"));
    }

    QQmlApplicationEngine engine;
    // QML does not re-evaluate qsTranslate() bindings on its own after a new
    // translator is installed; QQmlEngine::retranslate() is the documented hook
    // (covers settings, terminal "language", env hooks and resetPreferences).
    QObject::connect(&bridge, &witchfinder::QmlBridge::localeChanged, &engine,
                     &QQmlEngine::retranslate);
    engine.rootContext()->setContextProperty(QStringLiteral("backend"), &bridge);
    engine.rootContext()->setContextProperty(QStringLiteral("initialPage"),
                                             qEnvironmentVariableIntValue("WITCHFINDER_PAGE"));
    engine.rootContext()->setContextProperty(QStringLiteral("initialActivity"),
                                             qEnvironmentVariableIntValue("WITCHFINDER_ACTIVITY"));
    engine.rootContext()->setContextProperty(QStringLiteral("initialActivityTab"),
                                             qEnvironmentVariableIntValue("WITCHFINDER_ACTIVITY_TAB"));
    engine.rootContext()->setContextProperty(QStringLiteral("initialOverlay"),
                                             qEnvironmentVariable("WITCHFINDER_OVERLAY"));
    engine.rootContext()->setContextProperty(QStringLiteral("initialWidth"),
                                             qEnvironmentVariableIntValue("WITCHFINDER_WIDTH"));
    engine.rootContext()->setContextProperty(QStringLiteral("initialHeight"),
                                             qEnvironmentVariableIntValue("WITCHFINDER_HEIGHT"));

    engine.loadFromModule(QStringLiteral("WitchFinder"), QStringLiteral("Main"));
    if (engine.rootObjects().isEmpty()) {
        qCritical() << "WitchFinder: QML root failed to load";
        return 1;
    }
    if (auto* window = qobject_cast<QQuickWindow*>(engine.rootObjects().constFirst())) {
        window->setIcon(QIcon(QStringLiteral(":/icons/brand-mark.png")));
    }

    if (qEnvironmentVariableIsSet("WITCHFINDER_AUTOSTART")) {
        QTimer::singleShot(900, &bridge, [&bridge]() { bridge.start(); });
    }
    // QA hook: exercise runtime language switching (QML LanguageChange retranslation).
    if (qEnvironmentVariableIsSet("WITCHFINDER_LOCALE_AFTER")) {
        const QString locale = qEnvironmentVariable("WITCHFINDER_LOCALE_AFTER");
        const int delay = qEnvironmentVariableIntValue("WITCHFINDER_LOCALE_AFTER_MS") > 0
                              ? qEnvironmentVariableIntValue("WITCHFINDER_LOCALE_AFTER_MS")
                              : 1400;
        QTimer::singleShot(delay, &bridge, [&bridge, locale]() { bridge.setLocale(locale); });
    }
    if (qEnvironmentVariableIsSet("WITCHFINDER_CHECK_UPDATES")) {
        QTimer::singleShot(1200, &bridge, [&bridge]() { bridge.checkForUpdates(); });
    }
    // Optional QA/screenshot hook: grab the QML window contents to a PNG and quit.
    const QString shotPath = qEnvironmentVariable("WITCHFINDER_SHOT");
    if (!shotPath.isEmpty()) {
        const int delay = qEnvironmentVariableIntValue("WITCHFINDER_SHOT_DELAY") > 0
                              ? qEnvironmentVariableIntValue("WITCHFINDER_SHOT_DELAY")
                              : 1500;
        QTimer::singleShot(delay, &app, [&engine, &app, shotPath]() {
            if (auto* window = qobject_cast<QQuickWindow*>(engine.rootObjects().constFirst())) {
                window->grabWindow().save(shotPath);
            }
            app.quit();
        });
    }

    QObject::connect(&app, &QCoreApplication::aboutToQuit, &bridge, [&bridge]() { bridge.shutdown(); });
    const int rc = app.exec();

#ifdef _WIN32
    // Work around a third-party exit crash observed on some Radeon systems:
    // the AMD Radeon Settings host-service hook (amdihk64.dll) can fault while
    // it is unloaded during normal process teardown (BEX64 / 0xC0000005 in
    // "amdihk64.dll_unloaded"). All application cleanup (search cancel/wait,
    // QSettings writes, QML window close) has already completed before exec()
    // returns. When that hook is present, terminate without DLL detach
    // notifications instead of letting a driver bug mascarade as an app crash.
    if (GetModuleHandleW(L"amdihk64.dll") != nullptr) {
        std::fflush(nullptr);
        TerminateProcess(GetCurrentProcess(), static_cast<UINT>(rc));
        return rc;  // unreachable; keeps compilers happy
    }
#endif
    return rc;
}
