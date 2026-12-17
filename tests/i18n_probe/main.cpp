// QA probe for external i18n catalogs.
//
// Run from a working directory that contains i18n/<locale>.qm (the same lookup
// rule the product uses via src/ui/i18n.cpp). Every translation is compared
// against expected.json, which tests/test_i18n.ps1 generates from the .ts files.
#include <QCoreApplication>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonParseError>
#include <QStringList>

#include <cstdio>
#include <cstring>

#include "ui/i18n.h"

namespace {

int g_failures = 0;

void fail(const QString& message) {
    std::fprintf(stderr, "FAIL: %s\n", message.toUtf8().constData());
    ++g_failures;
}

void check(bool condition, const QString& message) {
    if (!condition) fail(message);
}

}  // namespace

int main(int argc, char** argv) {
    QCoreApplication app(argc, argv);
    QCoreApplication::setApplicationName(QStringLiteral("witchfinder_i18n_probe"));

    QString expectedPath;
    for (int i = 1; i < argc; ++i) {
        if (std::strcmp(argv[i], "--expected") == 0 && i + 1 < argc) {
            expectedPath = QString::fromLocal8Bit(argv[++i]);
        }
    }
    if (expectedPath.isEmpty()) {
        expectedPath = QCoreApplication::applicationDirPath() + QStringLiteral("/expected.json");
    }

    QFile file(expectedPath);
    if (!file.open(QIODevice::ReadOnly)) {
        std::fprintf(stderr, "cannot open expected JSON: %s\n",
                     expectedPath.toUtf8().constData());
        return 2;
    }
    QJsonParseError parseError{};
    const QJsonDocument document = QJsonDocument::fromJson(file.readAll(), &parseError);
    if (parseError.error != QJsonParseError::NoError || !document.isObject()) {
        std::fprintf(stderr, "invalid expected JSON: %s\n",
                     parseError.errorString().toUtf8().constData());
        return 2;
    }
    const QJsonObject root = document.object();

    const QStringList locales = witchfinder::I18n::availableLocales();
    check(locales.size() == 3, QStringLiteral("expected 3 available locales, got %1").arg(locales.size()));
    for (const char* wanted : {"zh_CN", "zh_TW", "en"}) {
        check(locales.contains(QString::fromLatin1(wanted)),
              QStringLiteral("availableLocales() is missing %1").arg(QString::fromLatin1(wanted)));
    }

    witchfinder::I18n& i18n = witchfinder::I18n::instance();

    // The product calls initialize() once; it should load a catalog for the
    // detected system language from the external i18n/ directory.
    i18n.initialize();
    check(i18n.isLoaded(), QStringLiteral("initialize() did not load any external catalog"));
    check(locales.contains(i18n.currentLocale()),
          QStringLiteral("initialize() selected an unexpected locale: %1").arg(i18n.currentLocale()));
    std::printf("initialize(): loaded=%d locale=%s\n", i18n.isLoaded() ? 1 : 0,
                i18n.currentLocale().toUtf8().constData());

    for (const QString& locale : locales) {
        const QJsonObject expected = root.value(locale).toObject();
        if (expected.isEmpty()) {
            fail(QStringLiteral("no expected translations for locale %1").arg(locale));
            continue;
        }
        const bool loaded = i18n.load(locale);
        check(loaded, QStringLiteral("I18n::load(%1) returned false (external .qm missing or invalid)").arg(locale));
        check(i18n.currentLocale() == locale,
              QStringLiteral("currentLocale()=%1 after load(%2)").arg(i18n.currentLocale(), locale));
        check(i18n.isLoaded(), QStringLiteral("isLoaded() is false after load(%1)").arg(locale));

        int compared = 0;
        int empty = 0;
        int mismatches = 0;
        for (auto it = expected.constBegin(); it != expected.constEnd(); ++it) {
            const QString key = it.key();
            const QString wanted = it.value().toString();
            const QString actual = i18n.t(key.toUtf8().constData());
            ++compared;
            if (actual.isEmpty()) ++empty;
            if (actual != wanted) {
                ++mismatches;
                if (mismatches <= 5) {
                    fail(QStringLiteral("locale=%1 key=%2 expected=[%3] actual=[%4]")
                             .arg(locale, key, wanted, actual));
                }
            }
        }
        // Also exercise the QString overload of t().
        const QStringList keys = expected.keys();
        if (!keys.isEmpty()) {
            const QString& k = keys.first();
            if (i18n.t(k) != expected.value(k).toString()) {
                fail(QStringLiteral("QString overload mismatch: locale=%1 key=%2").arg(locale, k));
            }
        }
        std::printf("locale=%s keys=%d mismatches=%d empty=%d\n", locale.toUtf8().constData(),
                    compared, mismatches, empty);
        if (empty > 0) fail(QStringLiteral("locale %1 has %2 empty translation(s)").arg(locale).arg(empty));
    }

    // Switch away and back: translators must actually be replaced. v0.2 uses
    // the Chinese source text as the key, so pick a key whose zh_CN and en
    // translations differ instead of hard-coding an old v0.1 dotted key.
    const QJsonObject tableZh = root.value(QStringLiteral("zh_CN")).toObject();
    const QJsonObject tableEn = root.value(QStringLiteral("en")).toObject();
    QString probeKey;
    for (auto it = tableEn.constBegin(); it != tableEn.constEnd(); ++it) {
        const QString zhValue = tableZh.value(it.key()).toString();
        if (!zhValue.isEmpty() && zhValue != it.value().toString()) {
            probeKey = it.key();
            break;
        }
    }
    check(!probeKey.isEmpty(), QStringLiteral("no distinguishing zh_CN/en key found in expected.json"));
    if (!probeKey.isEmpty()) {
        check(i18n.load(QStringLiteral("zh_CN")), QStringLiteral("switch to zh_CN failed"));
        check(i18n.t(probeKey) == tableZh.value(probeKey).toString(),
              QStringLiteral("zh_CN translation mismatch after switch (key length %1)").arg(probeKey.size()));
        check(i18n.load(QStringLiteral("en")), QStringLiteral("switch to en failed"));
        check(i18n.t(probeKey) == tableEn.value(probeKey).toString(),
              QStringLiteral("en translation mismatch after switch (key length %1)").arg(probeKey.size()));
    }

    // A nonexistent catalog must fail cleanly and keep the previous translator.
    const QString beforeLocale = i18n.currentLocale();
    const QString beforeValue = probeKey.isEmpty() ? i18n.t("WitchFinder") : i18n.t(probeKey);
    check(!i18n.load(QStringLiteral("xx_YY")), QStringLiteral("load(xx_YY) unexpectedly succeeded"));
    check(i18n.currentLocale() == beforeLocale,
          QStringLiteral("failed load changed currentLocale from %1 to %2").arg(beforeLocale, i18n.currentLocale()));
    const QString afterValue = probeKey.isEmpty() ? i18n.t("WitchFinder") : i18n.t(probeKey);
    check(afterValue == beforeValue, QStringLiteral("failed load changed the active translation"));

    if (g_failures == 0) {
        std::printf("I18N PROBE PASSED\n");
        return 0;
    }
    std::fprintf(stderr, "%d i18n probe failure(s)\n", g_failures);
    return 1;
}
