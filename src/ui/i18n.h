#pragma once

#include <QString>
#include <QStringList>
#include <memory>

namespace witchfinder {

/// Loads external Qt translation files (i18n/<locale>.qm) from disk. No
/// translations are embedded in the executable. UI text is referenced by keys.
class I18n {
public:
    static I18n& instance();

    /// Detects the system language and loads the matching external catalog.
    void initialize();

    /// Loads a locale (e.g. "zh_CN", "zh_TW", "en"). Returns false if no .qm
    /// catalog could be found or loaded.
    bool load(const QString& locale);

    QString currentLocale() const;
    bool isLoaded() const;

    static QStringList availableLocales();
    static QString t(const char* key);
    static QString t(const QString& key);

private:
    I18n();
    ~I18n();
    I18n(const I18n&) = delete;
    I18n& operator=(const I18n&) = delete;

    struct Impl;
    std::unique_ptr<Impl> impl_;
};

}  // namespace witchfinder
