#include "ui/qml_bridge.h"

#include <QClipboard>
#include <QCoreApplication>
#include <QDesktopServices>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QSettings>
#include <QThread>
#include <QTime>
#include <QTimer>
#include <QUrl>

#include <algorithm>
#include <cmath>
#include <memory>
#include <thread>

#include "ui/i18n.h"
#include "ui/resource_monitor.h"

namespace witchfinder {
namespace {

QString systemLocaleCode() {
    const QString name = QLocale::system().name();
    if (name.startsWith(QStringLiteral("zh_TW")) || name.startsWith(QStringLiteral("zh_HK")) ||
        name.startsWith(QStringLiteral("zh_MO"))) {
        return QStringLiteral("zh_TW");
    }
    if (name.startsWith(QStringLiteral("zh"))) return QStringLiteral("zh_CN");
    return QStringLiteral("en");
}

bool versionGreater(const QString& candidate, const QString& current) {
    auto nums = [](QString s) {
        s = s.trimmed();
        if (s.startsWith(QLatin1Char('v')) || s.startsWith(QLatin1Char('V'))) s.remove(0, 1);
        const int dash = s.indexOf(QLatin1Char('-'));
        if (dash >= 0) s = s.left(dash);
        QList<int> out;
        for (const QString& part : s.split(QLatin1Char('.'))) {
            bool ok = false;
            const int n = part.toInt(&ok);
            out << (ok ? n : 0);
        }
        while (out.size() < 3) out << 0;
        return out;
    };
    const QList<int> a = nums(candidate);
    const QList<int> b = nums(current);
    for (int i = 0; i < std::max(a.size(), b.size()); ++i) {
        const int x = i < a.size() ? a[i] : 0;
        const int y = i < b.size() ? b[i] : 0;
        if (x != y) return x > y;
    }
    return false;
}

}  // namespace

QmlBridge::QmlBridge(QObject* parent) : QObject(parent) {
    total_ = witchfinder::regionCount(defaultSearchConfig());
    lastLogMilestone_ = -1;

    QSettings settings(QStringLiteral("PillerBean"), QStringLiteral("WitchFinder"));
    dark_ = settings.value(QStringLiteral("ui/theme"), QStringLiteral("light")).toString() ==
            QStringLiteral("dark");
    gpuEnabled_ = settings.value(QStringLiteral("preview/gpuEnabled"), false).toBool();

    // The saved UI language is applied before QML is loaded (main calls
    // I18n::initialize first). A missing/corrupt catalog silently keeps the
    // system language selected by initialize().
    const QString savedLocale = settings.value(QStringLiteral("ui/language")).toString();
    if (!savedLocale.isEmpty() && savedLocale != I18n::instance().currentLocale()) {
        I18n::instance().load(savedLocale);
    }

    pollTimer_ = new QTimer(this);
    pollTimer_->setInterval(80);
    connect(pollTimer_, &QTimer::timeout, this, &QmlBridge::pollJob);

    monitor_ = std::make_unique<ResourceMonitor>();
    resourceTimer_ = new QTimer(this);
    resourceTimer_->setInterval(1000);
    connect(resourceTimer_, &QTimer::timeout, this, &QmlBridge::updateResourceUsage);
    resourceTimer_->start();
    updateResourceUsage();

    terminalBuffer_ = I18n::t(
        "WitchFinder 命令终端（预览）\n输入 help 查看命令；↑↓ 历史，Tab 补全。\n");
}

QmlBridge::~QmlBridge() {
    if (pollTimer_) pollTimer_->stop();
    if (resourceTimer_) resourceTimer_->stop();
    if (running_ || job_.isRunning()) {
        job_.requestCancel();
        job_.wait();
        running_ = false;
        cancelling_ = false;
    }
}

// ---------------------------------------------------------------------------
// Fixed scope / inputs
// ---------------------------------------------------------------------------

QString QmlBridge::version() const {
    return QStringLiteral("26.3");
}

int QmlBridge::threshold() const {
    return defaultSearchConfig().lowYThreshold;
}

int QmlBridge::regionMinX() const {
    return defaultSearchConfig().regionMinX;
}

int QmlBridge::regionMaxX() const {
    return defaultSearchConfig().regionMaxX;
}

int QmlBridge::regionMinZ() const {
    return defaultSearchConfig().regionMinZ;
}

int QmlBridge::regionMaxZ() const {
    return defaultSearchConfig().regionMaxZ;
}

int QmlBridge::regionCount() const {
    return static_cast<int>(witchfinder::regionCount(defaultSearchConfig()));
}

int QmlBridge::blockExtent() const {
    // One region = 512 blocks; 1024 regions across => 524,288 blocks.
    return (defaultSearchConfig().regionMaxX - defaultSearchConfig().regionMinX + 1) * 512;
}

int QmlBridge::gridColumns() const {
    return defaultSearchConfig().regionMaxX - defaultSearchConfig().regionMinX + 1;
}

int QmlBridge::hardwareThreads() const {
    return static_cast<int>(std::max(1u, std::thread::hardware_concurrency()));
}

int QmlBridge::threadCount() const {
    return hardwareThreads();
}

void QmlBridge::setSeed(const QString& value) {
    if (running_ || cancelling_) return;
    if (seed_ == value) return;
    seed_ = value;
    const QString trimmed = seed_.trimmed();
    std::int64_t parsedProbe = 0;
    if (!trimmed.isEmpty() && !parseSeed(trimmed.toStdString(), parsedProbe)) {
        errorKind_ = QStringLiteral("invalidSeed");
    } else if (errorKind_ == QStringLiteral("invalidSeed")) {
        errorKind_.clear();
    }
    // Results belong to the previous seed: never leave a stale /tp on screen
    // under a newly edited seed.
    if ((phase_ == QStringLiteral("completed") || phase_ == QStringLiteral("cancelled") ||
         phase_ == QStringLiteral("failed")) &&
        seed_.trimmed() != lastSearchedSeed_) {
        resetSession();
    }
    emit seedChanged();
    emit stateChanged();
}

void QmlBridge::setPlatform(int value) {
    if (running_ || cancelling_) return;
    value = std::clamp(value, 0, 1);
    if (platform_ == value) return;
    platform_ = value;
    resetSession();
    emit platformChanged();
    emit stateChanged();
}

void QmlBridge::setMode(int value) {
    if (running_ || cancelling_) return;
    value = std::clamp(value, 0, 1);
    if (mode_ == value) return;
    mode_ = value;
    resetSession();
    emit modeChanged();
    emit stateChanged();
}

QString QmlBridge::startBlockReason() const {
    if (running_ || cancelling_) return QStringLiteral("running");
    if (platform_ == 1) return QStringLiteral("bedrock");
    if (mode_ == 1) return QStringLiteral("farmMode");
    const QString trimmed = seed_.trimmed();
    if (trimmed.isEmpty()) return QStringLiteral("emptySeed");
    std::int64_t parsed = 0;
    if (!parseSeed(trimmed.toStdString(), parsed)) return QStringLiteral("invalidSeed");
    return QString();
}

bool QmlBridge::canStart() const {
    return startBlockReason().isEmpty() && !running_;
}

void QmlBridge::resetSession() {
    hits_.clear();
    progress_ = 0.0;
    processed_ = 0;
    liveHits_ = 0;
    elapsed_ = 0.0;
    total_ = witchfinder::regionCount(defaultSearchConfig());
    phase_ = QStringLiteral("idle");
    errorKind_.clear();
    lastLogMilestone_ = -1;
    lastSearchedSeed_.clear();
    // hits/progress are read through separate NOTIFY signals; make sure QML
    // drops stale rows/map markers when a setter clears the session.
    emit hitsChanged();
    emit progressChanged();
}

void QmlBridge::setErrorKind(const QString& kind) {
    if (errorKind_ == kind) return;
    errorKind_ = kind;
    emit stateChanged();
}

// ---------------------------------------------------------------------------
// Appearance / language
// ---------------------------------------------------------------------------

void QmlBridge::setDark(bool value) {
    if (dark_ == value) return;
    dark_ = value;
    QSettings settings(QStringLiteral("PillerBean"), QStringLiteral("WitchFinder"));
    settings.setValue(QStringLiteral("ui/theme"), dark_ ? QStringLiteral("dark") : QStringLiteral("light"));
    emit darkChanged();
}

void QmlBridge::toggleTheme() {
    setDark(!dark_);
}

QString QmlBridge::locale() const {
    const QString current = I18n::instance().currentLocale();
    return current.isEmpty() ? QStringLiteral("zh_CN") : current;
}

QStringList QmlBridge::locales() const {
    return I18n::availableLocales();
}

bool QmlBridge::setLocale(const QString& locale) {
    if (!I18n::availableLocales().contains(locale)) {
        setErrorKind(QStringLiteral("translation"));
        emit localeChanged();
        return false;
    }
    if (!I18n::instance().load(locale)) {
        setErrorKind(QStringLiteral("translation"));
        // Make QML re-read backend.locale and roll its combo back to the
        // language that is still loaded.
        emit localeChanged();
        return false;
    }
    QSettings settings(QStringLiteral("PillerBean"), QStringLiteral("WitchFinder"));
    settings.setValue(QStringLiteral("ui/language"), locale);
    if (errorKind_ == QStringLiteral("translation")) errorKind_.clear();
    emit localeChanged();
    emit stateChanged();
    return true;
}

void QmlBridge::resetPreferences() {
    setDark(false);
    setGpuEnabled(false);
    const QString sys = systemLocaleCode();
    if (I18n::instance().load(sys)) {
        QSettings settings(QStringLiteral("PillerBean"), QStringLiteral("WitchFinder"));
        settings.setValue(QStringLiteral("ui/language"), sys);
        emit localeChanged();
    }
    emit stateChanged();
}

// ---------------------------------------------------------------------------
// Session
// ---------------------------------------------------------------------------

bool QmlBridge::running() const {
    return running_;
}

bool QmlBridge::cancelling() const {
    return cancelling_;
}

void QmlBridge::appendProgressLog(const QString& line) {
    if (!progressLog_.isEmpty()) progressLog_ += QLatin1Char('\n');
    progressLog_ += line;
    emit progressLogChanged();
}

void QmlBridge::start() {
    if (running_ || cancelling_) return;
    const QString block = startBlockReason();
    if (!block.isEmpty()) {
        if (block == QStringLiteral("emptySeed") || block == QStringLiteral("invalidSeed")) {
            setErrorKind(QStringLiteral("invalidSeed"));
        }
        return;
    }

    std::int64_t parsed = 0;
    if (!parseSeed(seed_.trimmed().toStdString(), parsed)) {
        setErrorKind(QStringLiteral("invalidSeed"));
        return;
    }

    SearchConfig config = defaultSearchConfig();
    config.seed = parsed;

    resetSession();
    lastSearchedSeed_ = seed_.trimmed();
    running_ = true;
    cancelling_ = false;
    phase_ = QStringLiteral("running");
    errorKind_.clear();
    clock_.start();
    elapsed_ = 0.0;
    progress_ = 0.0;
    processed_ = 0;
    total_ = witchfinder::regionCount(config);
    liveHits_ = 0;
    hits_.clear();

    const QString startLine = I18n::t(
        "开始搜索：种子 %1 · Minecraft Java 26.3 · 普通世界 · 区域 −512…511 · 估算 Y ≤ −40")
        .arg(QString::number(static_cast<long long>(parsed)));
    appendProgressLog(startLine);

    if (!job_.start(config)) {
        running_ = false;
        phase_ = QStringLiteral("failed");
        errorKind_ = QStringLiteral("internal");
        appendProgressLog(I18n::t("搜索失败：内部错误。"));
        emit progressChanged();
        emit stateChanged();
        return;
    }
    pollTimer_->start();
    emit hitsChanged();
    emit progressChanged();
    emit stateChanged();
}

void QmlBridge::cancel() {
    if (!running_ || cancelling_) return;
    cancelling_ = true;
    phase_ = QStringLiteral("cancelling");
    job_.requestCancel();
    appendProgressLog(I18n::t("正在停止搜索…"));
    emit stateChanged();
}

void QmlBridge::pollJob() {
    if (!running_) return;

    if (!job_.isFinished()) {
        const SearchProgress p = job_.progress();
        processed_ = p.processedRegions;
        if (p.totalRegions > 0) total_ = p.totalRegions;
        liveHits_ = p.hits;
        progress_ = total_ > 0 ? std::clamp(static_cast<double>(processed_) / static_cast<double>(total_), 0.0, 1.0) : 0.0;
        elapsed_ = clock_.isValid() ? static_cast<double>(clock_.elapsed()) / 1000.0 : 0.0;

        const int pct = static_cast<int>(progress_ * 100.0);
        for (const int milestone : {25, 50, 75}) {
            if (pct >= milestone && lastLogMilestone_ < milestone) {
                lastLogMilestone_ = milestone;
                appendProgressLog(
                    I18n::t("进度 %1% · 已扫描 %2 / %3 个区域 · 命中 %4")
                        .arg(pct)
                        .arg(processed_)
                        .arg(total_)
                        .arg(liveHits_));
            }
        }
        emit progressChanged();
        return;
    }

    pollTimer_->stop();
    job_.wait();
    const SearchOutcome outcome = job_.takeOutcome();
    running_ = false;
    cancelling_ = false;
    processed_ = outcome.progress.processedRegions;
    if (outcome.progress.totalRegions > 0) total_ = outcome.progress.totalRegions;
    liveHits_ = outcome.progress.hits;
    elapsed_ = outcome.elapsedSeconds >= 0.0 && outcome.elapsedSeconds > 0.0
                   ? outcome.elapsedSeconds
                   : (clock_.isValid() ? static_cast<double>(clock_.elapsed()) / 1000.0 : 0.0);
    progress_ = (total_ > 0 && !outcome.cancelled && outcome.error == SearchError::None &&
                 outcome.progress.completed)
                    ? 1.0
                    : (total_ > 0 ? std::clamp(static_cast<double>(processed_) / static_cast<double>(total_), 0.0, 1.0) : 0.0);

    hits_.clear();
    hits_.reserve(static_cast<int>(outcome.hits.size()));
    int rank = 1;
    for (const SearchHit& h : outcome.hits) {
        QVariantMap item;
        item.insert(QStringLiteral("rank"), rank++);
        item.insert(QStringLiteral("approxY"), h.approxY);
        item.insert(QStringLiteral("x"), h.x);
        item.insert(QStringLiteral("z"), h.z);
        item.insert(QStringLiteral("tp"), QString::fromStdString(tpCommand(h)));
        const double dist = std::hypot(static_cast<double>(h.x), static_cast<double>(h.z));
        item.insert(QStringLiteral("distance"), static_cast<int>(std::lround(dist)));
        hits_.append(item);
    }

    if (outcome.error != SearchError::None) {
        phase_ = QStringLiteral("failed");
        errorKind_ = QStringLiteral("internal");
        appendProgressLog(I18n::t("搜索失败：内部错误。"));
    } else if (outcome.cancelled) {
        phase_ = QStringLiteral("cancelled");
        appendProgressLog(
            I18n::t("搜索已停止 · 已扫描 %1 / %2 个区域 · 保留 %3 条结果 · 用时 %4 s")
                .arg(processed_)
                .arg(total_)
                .arg(hits_.size())
                .arg(QString::number(elapsed_, 'f', 2)));
    } else {
        phase_ = QStringLiteral("completed");
        appendProgressLog(I18n::t("搜索完成 · 命中 %1 条 · 用时 %2 s")
                              .arg(hits_.size())
                              .arg(QString::number(elapsed_, 'f', 2)));
    }

    emit hitsChanged();
    emit progressChanged();
    emit stateChanged();
}

void QmlBridge::clearResults() {
    if (running_ || cancelling_) return;
    resetSession();
    emit hitsChanged();
    emit progressChanged();
    emit stateChanged();
}

void QmlBridge::clearError() {
    if (errorKind_.isEmpty()) return;
    errorKind_.clear();
    emit stateChanged();
}

bool QmlBridge::shutdown() {
    if (pollTimer_) pollTimer_->stop();
    if (running_ || job_.isRunning()) {
        job_.requestCancel();
        job_.wait();
        running_ = false;
        cancelling_ = false;
        phase_ = QStringLiteral("cancelled");
    }
    return true;
}

// ---------------------------------------------------------------------------
// GPU / hardware panel
// ---------------------------------------------------------------------------

void QmlBridge::setGpuEnabled(bool value) {
    if (gpuEnabled_ == value) return;
    gpuEnabled_ = value;
    QSettings settings(QStringLiteral("PillerBean"), QStringLiteral("WitchFinder"));
    settings.setValue(QStringLiteral("preview/gpuEnabled"), gpuEnabled_);
    emit gpuChanged();
}

void QmlBridge::updateResourceUsage() {
    if (!monitor_) return;
    const ResourceUsage u = monitor_->sample();
    const int cpu = u.cpuPercent >= 0.0 ? static_cast<int>(std::lround(u.cpuPercent)) : -1;
    const int gpu = u.gpuPercent >= 0.0 ? static_cast<int>(std::lround(u.gpuPercent)) : -1;
    const int ram = u.ramPercent >= 0.0 ? static_cast<int>(std::lround(u.ramPercent)) : -1;
    const QString dash = QStringLiteral("—");
    const QString text = QStringLiteral("CPU %1 · GPU %2 · RAM %3")
                             .arg(cpu >= 0 ? QString::number(cpu) + QLatin1Char('%') : dash)
                             .arg(gpu >= 0 ? QString::number(gpu) + QLatin1Char('%') : dash)
                             .arg(ram >= 0 ? QString::number(ram) + QLatin1Char('%') : dash);
    if (cpu == cpuPercent_ && gpu == gpuPercent_ && ram == ramPercent_ && text == resourceText_) return;
    cpuPercent_ = cpu;
    gpuPercent_ = gpu;
    ramPercent_ = ram;
    resourceText_ = text;
    emit resourcesChanged();
}

// ---------------------------------------------------------------------------
// Clipboard / URLs / updates
// ---------------------------------------------------------------------------

void QmlBridge::copyText(const QString& text) {
    if (auto* clipboard = QGuiApplication::clipboard()) clipboard->setText(text);
}

void QmlBridge::openUrl(const QString& url) {
    const QUrl u(url);
    if (u.isValid() && (u.scheme() == QStringLiteral("https") || u.scheme() == QStringLiteral("http")) &&
        !u.host().isEmpty()) {
        QDesktopServices::openUrl(u);
    }
}

void QmlBridge::openReleasesPage() {
    const QString url = releaseUrl_.isEmpty()
                            ? QStringLiteral("https://github.com/PillerBean/WitchFinder/releases")
                            : releaseUrl_;
    openUrl(url);
}

void QmlBridge::checkForUpdates() {
    if (updateInFlight_) return;
    updateInFlight_ = true;
    updateState_ = QStringLiteral("checking");
    updateMessage_.clear();
    latestVersion_.clear();
    releaseUrl_.clear();
    emit updateStateChanged();

    if (!network_) network_ = new QNetworkAccessManager(this);
    QNetworkRequest request(
        QUrl(QStringLiteral("https://api.github.com/repos/PillerBean/WitchFinder/releases/latest")));
    request.setHeader(QNetworkRequest::UserAgentHeader,
                      QStringLiteral("WitchFinder/") + QString::fromLatin1(kAppVersion));
    request.setRawHeader("Accept", "application/vnd.github+json");
    QNetworkReply* reply = network_->get(request);
    connect(reply, &QNetworkReply::finished, this, [this, reply]() {
        applyUpdateReply(reply);
        reply->deleteLater();
    });
}

void QmlBridge::applyUpdateReply(QNetworkReply* reply) {
    updateInFlight_ = false;
    const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    const QByteArray body = reply->readAll();
    if (status == 200) {
        const QJsonObject obj = QJsonDocument::fromJson(body).object();
        latestVersion_ = obj.value(QStringLiteral("tag_name")).toString();
        releaseUrl_ = obj.value(QStringLiteral("html_url")).toString();
        if (latestVersion_.isEmpty()) {
            updateState_ = QStringLiteral("error");
            updateMessage_ = QStringLiteral("GitHub API 返回的 Release 信息缺少 tag_name。");
        } else if (versionGreater(latestVersion_, QString::fromLatin1(kAppVersion))) {
            updateState_ = QStringLiteral("available");
            updateMessage_.clear();
        } else {
            updateState_ = QStringLiteral("upToDate");
            updateMessage_.clear();
        }
    } else if (status == 404) {
        updateState_ = QStringLiteral("noRelease");
        updateMessage_.clear();
        latestVersion_.clear();
        releaseUrl_ = QStringLiteral("https://github.com/PillerBean/WitchFinder/releases");
    } else {
        updateState_ = QStringLiteral("error");
        updateMessage_ = reply->errorString();
        if (updateMessage_.isEmpty()) {
            updateMessage_ = QStringLiteral("HTTP %1").arg(status);
        }
        releaseUrl_ = QStringLiteral("https://github.com/PillerBean/WitchFinder/releases");
    }
    emit updateStateChanged();
}

// ---------------------------------------------------------------------------
// Command terminal (preview; basic commands are wired)
// ---------------------------------------------------------------------------

QVariantMap QmlBridge::completeCommand(const QString& text, int cursor) const {
    QVariantMap result;
    QStringList items;
    int replaceStart = 0;
    bool appendSpace = true;
    const int effectiveCursor = std::clamp(cursor, 0, static_cast<int>(text.size()));
    const QString before = text.left(effectiveCursor);

    if (before.contains(QLatin1Char(' '))) {
        const int tokenStart = before.lastIndexOf(QLatin1Char(' ')) + 1;
        replaceStart = tokenStart;
        const QString token = before.mid(tokenStart);
        const QString command = before.left(before.indexOf(QLatin1Char(' '))).trimmed().toLower();
        if (command == QStringLiteral("theme")) {
            for (const QString& v : {QStringLiteral("light"), QStringLiteral("dark")}) {
                if (v.startsWith(token)) items << v;
            }
            appendSpace = false;
        } else if (command == QStringLiteral("language")) {
            for (const QString& v : locales()) {
                if (v.startsWith(token)) items << v;
            }
            appendSpace = false;
        }
    } else {
        for (const QString& cmd : {QStringLiteral("help"), QStringLiteral("status"), QStringLiteral("version"),
                                   QStringLiteral("seed"), QStringLiteral("start"), QStringLiteral("cancel"),
                                   QStringLiteral("clear"), QStringLiteral("theme"), QStringLiteral("language")}) {
            if (cmd.startsWith(before.trimmed())) items << cmd;
        }
    }
    result.insert(QStringLiteral("items"), items);
    result.insert(QStringLiteral("replaceStart"), replaceStart);
    result.insert(QStringLiteral("appendSpace"), appendSpace);
    return result;
}

QString QmlBridge::runCommand(const QString& rawLine) {
    const QString line = rawLine.trimmed();
    if (line.isEmpty()) return QString();
    const int firstSpace = line.indexOf(QLatin1Char(' '));
    const QString cmd = (firstSpace < 0 ? line : line.left(firstSpace)).toLower();
    const QString arg = firstSpace < 0 ? QString() : line.mid(firstSpace + 1).trimmed();

    if (cmd == QStringLiteral("help")) {
        return I18n::t(
            "可用命令：help · status · version · seed <值> · start · cancel · clear · theme <light|dark> · language <zh_CN|zh_TW|en>\n命令终端目前为界面预览，以上基础命令可用。");
    }
    if (cmd == QStringLiteral("version")) {
        return QStringLiteral("WitchFinder v") + QString::fromLatin1(kAppVersion);
    }
    if (cmd == QStringLiteral("status")) {
        if (running_) {
            return I18n::t("正在搜索… %1% · 已扫描 %2 / %3 · 命中 %4")
                .arg(static_cast<int>(progress_ * 100.0))
                .arg(processed_)
                .arg(total_)
                .arg(liveHits_);
        }
        QString phaseText = I18n::t("就绪");
        if (phase_ == QStringLiteral("completed")) phaseText = I18n::t("已完成");
        else if (phase_ == QStringLiteral("cancelled")) phaseText = I18n::t("已停止");
        else if (phase_ == QStringLiteral("failed")) phaseText = I18n::t("失败");
        return I18n::t("阶段：%1 · 结果 %2 条 · 用时 %3 s")
            .arg(phaseText)
            .arg(hits_.size())
            .arg(QString::number(elapsed_, 'f', 2));
    }
    if (cmd == QStringLiteral("seed")) {
        if (arg.isEmpty()) return I18n::t("用法：seed <世界种子>");
        setSeed(arg);
        return I18n::t("世界种子已设为 %1。").arg(seed_);
    }
    if (cmd == QStringLiteral("start")) {
        if (running_) return I18n::t("正在搜索中，请稍候。");
        const QString block = startBlockReason();
        if (!block.isEmpty()) {
            if (block == QStringLiteral("bedrock")) return I18n::t("无法开始：当前为基岩版界面预览（搜索仅支持 Java）。");
            if (block == QStringLiteral("farmMode")) return I18n::t("无法开始：农场规划尚未接入。");
            return I18n::t("无法开始：请先填写有效的世界种子。");
        }
        start();
        return I18n::t("已开始搜索。");
    }
    if (cmd == QStringLiteral("cancel")) {
        if (!running_) return I18n::t("当前没有正在运行的搜索。");
        cancel();
        return I18n::t("已请求停止搜索。");
    }
    if (cmd == QStringLiteral("clear")) {
        if (running_) return I18n::t("搜索进行中，暂不能清空结果。");
        clearResults();
        terminalBuffer_.clear();
        emit terminalBufferChanged();
        return QStringLiteral("__CLEAR__");
    }
    if (cmd == QStringLiteral("theme")) {
        if (arg == QStringLiteral("dark")) {
            setDark(true);
            return I18n::t("主题已切换为深色。");
        }
        if (arg == QStringLiteral("light")) {
            setDark(false);
            return I18n::t("主题已切换为浅色。");
        }
        return I18n::t("用法：theme <light|dark>");
    }
    if (cmd == QStringLiteral("language")) {
        if (arg.isEmpty()) return I18n::t("用法：language <zh_CN|zh_TW|en>");
        if (setLocale(arg)) return I18n::t("界面语言已切换为 %1。").arg(arg);
        return I18n::t("无法加载语言文件：%1").arg(arg);
    }
    return I18n::t("未知命令：%1。输入 help 查看命令。").arg(cmd);
}

}  // namespace witchfinder
