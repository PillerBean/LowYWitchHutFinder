#include <QApplication>
#include <QFile>
#include <QFont>
#include <QFontDatabase>
#include <QIcon>
#include <QPalette>
#include <QStyleFactory>

#include "core/model/types.h"
#include "ui/i18n.h"
#include "ui/main_window.h"

int main(int argc, char** argv) {
    QApplication app(argc, argv);
    QApplication::setApplicationName(QStringLiteral("LowYWitchHutFinder"));
    QApplication::setApplicationVersion(QString::fromUtf8(lywh::kAppVersion));
    QApplication::setOrganizationName(QStringLiteral("PillerBean"));

    QApplication::setStyle(QStyleFactory::create(QStringLiteral("Fusion")));

    QPalette palette;
    palette.setColor(QPalette::Window, QColor(QStringLiteral("#0F1712")));
    palette.setColor(QPalette::WindowText, QColor(QStringLiteral("#E8F0E9")));
    palette.setColor(QPalette::Base, QColor(QStringLiteral("#121B15")));
    palette.setColor(QPalette::AlternateBase, QColor(QStringLiteral("#17231B")));
    palette.setColor(QPalette::Text, QColor(QStringLiteral("#E8F0E9")));
    palette.setColor(QPalette::Button, QColor(QStringLiteral("#1C2A21")));
    palette.setColor(QPalette::ButtonText, QColor(QStringLiteral("#C9D9CC")));
    palette.setColor(QPalette::Highlight, QColor(QStringLiteral("#32734B")));
    palette.setColor(QPalette::HighlightedText, QColor(QStringLiteral("#E8F0E9")));
    palette.setColor(QPalette::PlaceholderText, QColor(QStringLiteral("#6E8174")));
    palette.setColor(QPalette::ToolTipBase, QColor(QStringLiteral("#17231B")));
    palette.setColor(QPalette::ToolTipText, QColor(QStringLiteral("#E8F0E9")));
    app.setPalette(palette);

    const QStringList families = QFontDatabase::families();
    QFont uiFont(QStringLiteral("Microsoft YaHei UI"), 10);
    if (!families.contains(QStringLiteral("Microsoft YaHei UI"))) {
        uiFont = QFont(QStringLiteral("Segoe UI"), 10);
    }
    app.setFont(uiFont);

    QFile styleFile(QStringLiteral(":/styles.qss"));
    if (styleFile.open(QIODevice::ReadOnly)) {
        app.setStyleSheet(QString::fromUtf8(styleFile.readAll()));
    }

    const QIcon appIcon(QStringLiteral(":/app.png"));
    if (!appIcon.isNull()) app.setWindowIcon(appIcon);

    lywh::I18n::instance().initialize();

    lywh::MainWindow window;
    window.show();
    return app.exec();
}
