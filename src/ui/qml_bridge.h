#pragma once

#include <QElapsedTimer>
#include <QObject>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

#include <memory>

#include "app/search_job.h"
#include "core/model/types.h"

class QNetworkAccessManager;
class QNetworkReply;
class QTimer;

namespace witchfinder {

class ResourceMonitor;

/// Qt/QML presentation adapter for WitchFinder v0.2.
///
/// owns the SearchJob and all UI-facing state. The core/app layers stay free of
/// Qt: this class is the only place where core types are turned into QML
/// properties/signals. QML binds to the context property named "backend".
class QmlBridge : public QObject {
    Q_OBJECT

    // ---- Fixed v0.2 search scope (mirrors defaultSearchConfig) ----
    Q_PROPERTY(QString seed READ seed WRITE setSeed NOTIFY seedChanged)
    Q_PROPERTY(int platform READ platform WRITE setPlatform NOTIFY platformChanged)  // 0 Java, 1 Bedrock
    Q_PROPERTY(QString version READ version CONSTANT)                                // game version "26.3"
    Q_PROPERTY(int mode READ mode WRITE setMode NOTIFY modeChanged)                  // 0 low-Y, 1 farm planning preview
    Q_PROPERTY(int threshold READ threshold CONSTANT)
    Q_PROPERTY(int regionMinX READ regionMinX CONSTANT)
    Q_PROPERTY(int regionMaxX READ regionMaxX CONSTANT)
    Q_PROPERTY(int regionMinZ READ regionMinZ CONSTANT)
    Q_PROPERTY(int regionMaxZ READ regionMaxZ CONSTANT)
    Q_PROPERTY(int regionCount READ regionCount CONSTANT)
    Q_PROPERTY(int blockExtent READ blockExtent CONSTANT)
    Q_PROPERTY(int gridColumns READ gridColumns CONSTANT)
    Q_PROPERTY(int threadCount READ threadCount CONSTANT)
    Q_PROPERTY(int hardwareThreads READ hardwareThreads CONSTANT)

    // ---- Appearance / language ----
    Q_PROPERTY(bool dark READ dark WRITE setDark NOTIFY darkChanged)
    Q_PROPERTY(QString locale READ locale NOTIFY localeChanged)
    Q_PROPERTY(QStringList locales READ locales CONSTANT)

    // ---- Search session ----
    Q_PROPERTY(bool running READ running NOTIFY stateChanged)
    Q_PROPERTY(bool cancelling READ cancelling NOTIFY stateChanged)
    Q_PROPERTY(bool searchRunning READ running NOTIFY stateChanged)
    Q_PROPERTY(QString phase READ phase NOTIFY stateChanged)
    Q_PROPERTY(bool canStart READ canStart NOTIFY stateChanged)
    Q_PROPERTY(QString startBlockReason READ startBlockReason NOTIFY stateChanged)
    Q_PROPERTY(QString errorKind READ errorKind NOTIFY stateChanged)
    Q_PROPERTY(double progress READ progress NOTIFY progressChanged)
    Q_PROPERTY(qint64 processed READ processed NOTIFY progressChanged)
    Q_PROPERTY(qint64 total READ total NOTIFY progressChanged)
    Q_PROPERTY(int liveHits READ liveHits NOTIFY progressChanged)
    Q_PROPERTY(double elapsedSeconds READ elapsedSeconds NOTIFY progressChanged)
    Q_PROPERTY(int resultCount READ resultCount NOTIFY hitsChanged)
    Q_PROPERTY(QVariantList hits READ hits NOTIFY hitsChanged)

    // ---- Activity dock ----
    Q_PROPERTY(QString progressLog READ progressLog NOTIFY progressLogChanged)
    Q_PROPERTY(QString feedbackLog READ feedbackLog NOTIFY feedbackLogChanged)
    Q_PROPERTY(QString logText READ logText NOTIFY logTextChanged)
    Q_PROPERTY(QString terminalBuffer READ terminalBuffer NOTIFY terminalBufferChanged)

    // ---- GPU / hardware panel (OpenCL backend is preview-only in v0.2) ----
    Q_PROPERTY(bool gpuEnabled READ gpuEnabled WRITE setGpuEnabled NOTIFY gpuChanged)
    Q_PROPERTY(bool gpuProbing READ gpuProbing NOTIFY gpuChanged)
    Q_PROPERTY(bool gpuAvailable READ gpuAvailable NOTIFY gpuChanged)
    Q_PROPERTY(bool searchUsesGpu READ searchUsesGpu NOTIFY gpuChanged)
    Q_PROPERTY(QString resourceText READ resourceText NOTIFY resourcesChanged)
    Q_PROPERTY(int cpuPercent READ cpuPercent NOTIFY resourcesChanged)
    Q_PROPERTY(int gpuPercent READ gpuPercent NOTIFY resourcesChanged)
    Q_PROPERTY(int ramPercent READ ramPercent NOTIFY resourcesChanged)

    // ---- Check for updates (GitHub Releases only) ----
    Q_PROPERTY(QString updateState READ updateState NOTIFY updateStateChanged)
    Q_PROPERTY(QString updateMessage READ updateMessage NOTIFY updateStateChanged)
    Q_PROPERTY(QString latestVersion READ latestVersion NOTIFY updateStateChanged)
    Q_PROPERTY(QString releaseUrl READ releaseUrl NOTIFY updateStateChanged)

public:
    explicit QmlBridge(QObject* parent = nullptr);
    ~QmlBridge() override;

    // -- fixed inputs / scope --
    QString seed() const { return seed_; }
    void setSeed(const QString& value);
    int platform() const { return platform_; }
    void setPlatform(int value);
    QString version() const;
    int mode() const { return mode_; }
    void setMode(int value);
    int threshold() const;
    int regionMinX() const;
    int regionMaxX() const;
    int regionMinZ() const;
    int regionMaxZ() const;
    int regionCount() const;
    int blockExtent() const;
    int gridColumns() const;
    int threadCount() const;
    int hardwareThreads() const;

    // -- appearance / language --
    bool dark() const { return dark_; }
    void setDark(bool value);
    QString locale() const;
    QStringList locales() const;

    // -- session --
    bool running() const;
    bool cancelling() const;
    QString phase() const { return phase_; }
    bool canStart() const;
    QString startBlockReason() const;
    QString errorKind() const { return errorKind_; }
    double progress() const { return progress_; }
    qint64 processed() const { return processed_; }
    qint64 total() const { return total_; }
    int liveHits() const { return liveHits_; }
    double elapsedSeconds() const { return elapsed_; }
    int resultCount() const { return hits_.size(); }
    QVariantList hits() const { return hits_; }

    // -- activity --
    QString progressLog() const { return progressLog_; }
    QString feedbackLog() const { return feedbackLog_; }
    QString logText() const { return logText_; }
    QString terminalBuffer() const { return terminalBuffer_; }

    // -- GPU / hardware --
    bool gpuEnabled() const { return gpuEnabled_; }
    void setGpuEnabled(bool value);
    bool gpuProbing() const { return false; }
    bool gpuAvailable() const { return false; }
    bool searchUsesGpu() const { return false; }
    QString resourceText() const { return resourceText_; }
    int cpuPercent() const { return cpuPercent_; }
    int gpuPercent() const { return gpuPercent_; }
    int ramPercent() const { return ramPercent_; }

    // -- updates --
    QString updateState() const { return updateState_; }
    QString updateMessage() const { return updateMessage_; }
    QString latestVersion() const { return latestVersion_; }
    QString releaseUrl() const { return releaseUrl_; }

    // -- actions --
    Q_INVOKABLE void start();
    Q_INVOKABLE void cancel();
    Q_INVOKABLE void clearResults();
    Q_INVOKABLE void clearError();
    Q_INVOKABLE bool setLocale(const QString& locale);
    Q_INVOKABLE void toggleTheme();
    Q_INVOKABLE void resetPreferences();
    Q_INVOKABLE void copyText(const QString& text);
    Q_INVOKABLE void openUrl(const QString& url);
    Q_INVOKABLE void checkForUpdates();
    Q_INVOKABLE void openReleasesPage();
    Q_INVOKABLE QString runCommand(const QString& line);
    Q_INVOKABLE QVariantMap completeCommand(const QString& text, int cursor) const;
    Q_INVOKABLE bool shutdown();

signals:
    void seedChanged();
    void platformChanged();
    void modeChanged();
    void darkChanged();
    void localeChanged();
    void stateChanged();
    void progressChanged();
    void hitsChanged();
    void progressLogChanged();
    void feedbackLogChanged();
    void logTextChanged();
    void terminalBufferChanged();
    void gpuChanged();
    void resourcesChanged();
    void updateStateChanged();

private:
    void pollJob();
    void resetSession();
    void appendProgressLog(const QString& line);
    void setErrorKind(const QString& kind);
    void updateResourceUsage();
    void applyUpdateReply(QNetworkReply* reply);
    QString seedError(const QString& text) const;

    SearchJob job_;
    bool running_ = false;
    bool cancelling_ = false;
    QString phase_ = QStringLiteral("idle");
    QString errorKind_;
    QString seed_;
    QString lastSearchedSeed_;
    int platform_ = 0;
    int mode_ = 0;

    QVariantList hits_;
    double progress_ = 0.0;
    qint64 processed_ = 0;
    qint64 total_ = 0;
    int liveHits_ = 0;
    double elapsed_ = 0.0;
    QElapsedTimer clock_;
    QTimer* pollTimer_ = nullptr;
    QTimer* resourceTimer_ = nullptr;

    bool dark_ = false;
    bool gpuEnabled_ = false;

    QString progressLog_;
    QString feedbackLog_;
    QString logText_;
    QString terminalBuffer_;

    // hardware sampling
    std::unique_ptr<ResourceMonitor> monitor_;
    QString resourceText_ = QStringLiteral("CPU — · GPU — · RAM —");
    int cpuPercent_ = -1;
    int gpuPercent_ = -1;
    int ramPercent_ = -1;

    // update checker
    QNetworkAccessManager* network_ = nullptr;
    QString updateState_ = QStringLiteral("idle");
    QString updateMessage_;
    QString latestVersion_;
    QString releaseUrl_;
    bool updateInFlight_ = false;

    int lastLogMilestone_ = -1;
};

}  // namespace witchfinder
