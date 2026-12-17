#include "ui/i18n.h"

#include <QCoreApplication>
#include <QDir>
#include <QFileInfo>
#include <QLocale>
#include <QSet>
#include <QTranslator>

#include <memory>

namespace witchfinder {
namespace {

constexpr const char* kContext = "WitchFinder";

QString localeFromSystem() {
    const QString name = QLocale::system().name();  // e.g. "zh_CN", "en_US"
    if (name.startsWith("zh_TW") || name.startsWith("zh_HK") || name.startsWith("zh_MO")) {
        return QStringLiteral("zh_TW");
    }
    if (name.startsWith("zh")) {
        return QStringLiteral("zh_CN");
    }
    return QStringLiteral("en");
}

QStringList catalogSearchPaths(const QString& locale) {
    const QString fileName = locale + QStringLiteral(".qm");
    QStringList dirs;
    const QString appDir = QCoreApplication::applicationDirPath();
    QDir dir(appDir);
    for (int i = 0; i < 6; ++i) {
        dirs << dir.absoluteFilePath(QStringLiteral("i18n"));
        if (!dir.cdUp()) break;
    }
    dirs << QDir::current().absoluteFilePath(QStringLiteral("i18n"));

    QStringList paths;
    QSet<QString> seen;
    for (const QString& d : dirs) {
        const QString p = QDir(d).absoluteFilePath(fileName);
        if (seen.contains(p)) continue;
        seen.insert(p);
        paths << p;
    }
    return paths;
}

}  // namespace

struct I18n::Impl {
    std::unique_ptr<QTranslator> translator;
    QString locale;
    bool loaded = false;
};

I18n::I18n() : impl_(std::make_unique<Impl>()) {}
I18n::~I18n() = default;

I18n& I18n::instance() {
    static I18n instance;
    return instance;
}

void I18n::initialize() {
    if (impl_->loaded) return;
    const QString preferred = localeFromSystem();
    if (!load(preferred)) {
        if (preferred != QStringLiteral("en")) load(QStringLiteral("en"));
    }
}

bool I18n::load(const QString& locale) {
    auto* app = QCoreApplication::instance();
    if (!app) return false;

    for (const QString& path : catalogSearchPaths(locale)) {
        if (!QFileInfo::exists(path)) continue;
        auto candidate = std::make_unique<QTranslator>();
        if (!candidate->load(path)) continue;
        if (impl_->translator) app->removeTranslator(impl_->translator.get());
        app->installTranslator(candidate.get());
        impl_->translator = std::move(candidate);
        impl_->locale = locale;
        impl_->loaded = true;
        return true;
    }
    return false;
}

QString I18n::currentLocale() const {
    return impl_->locale;
}

bool I18n::isLoaded() const {
    return impl_->loaded;
}

QStringList I18n::availableLocales() {
    return {QStringLiteral("zh_CN"), QStringLiteral("zh_TW"), QStringLiteral("en")};
}

QString I18n::t(const char* key) {
    return QCoreApplication::translate(kContext, key);
}

QString I18n::t(const QString& key) {
    std::string raw = key.toStdString();
    return QCoreApplication::translate(kContext, raw.c_str());
}

}  // namespace witchfinder
