#include "ui/main_window.h"

#include <QCloseEvent>
#include <QColor>
#include <QComboBox>
#include <QFont>
#include <QFontDatabase>
#include <QFrame>
#include <QHBoxLayout>
#include <QHeaderView>
#include <QIcon>
#include <QLabel>
#include <QLineEdit>
#include <QPixmap>
#include <QProgressBar>
#include <QPushButton>
#include <QSignalBlocker>
#include <QStackedWidget>
#include <QTableWidget>
#include <QTableWidgetItem>
#include <QVBoxLayout>
#include <QWidget>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <utility>

#include "core/model/types.h"
#include "ui/i18n.h"

namespace lywh {
namespace {

QString uiText(const char* key) {
    return I18n::t(key);
}

QTableWidgetItem* centeredItem(const QString& text) {
    auto* item = new QTableWidgetItem(text);
    item->setTextAlignment(Qt::AlignCenter);
    item->setFlags(Qt::ItemIsSelectable | Qt::ItemIsEnabled);
    return item;
}

}  // namespace

MainWindow::MainWindow(QWidget* parent) : QMainWindow(parent) {
    setMinimumSize(860, 620);
    resize(1040, 720);
    buildUi();

    pollTimer_.setInterval(80);
    connect(&pollTimer_, &QTimer::timeout, this, &MainWindow::pollJob);

    populateLanguageCombo();
    retranslateUi();
}

MainWindow::~MainWindow() {
    pollTimer_.stop();
    job_.requestCancel();
    job_.wait();
}

void MainWindow::buildUi() {
    auto* root = new QWidget(this);
    root->setObjectName(QStringLiteral("root"));
    auto* rootLayout = new QVBoxLayout(root);
    rootLayout->setContentsMargins(24, 20, 24, 16);
    rootLayout->setSpacing(14);

    // ---- Header -----------------------------------------------------------
    auto* header = new QHBoxLayout();
    header->setSpacing(12);
    logoLabel_ = new QLabel(root);
    logoLabel_->setObjectName(QStringLiteral("logo"));
    logoLabel_->setFixedSize(42, 42);
    QPixmap logo(QStringLiteral(":/app.png"));
    if (!logo.isNull()) {
        logoLabel_->setPixmap(logo.scaled(42, 42, Qt::KeepAspectRatio, Qt::SmoothTransformation));
    }
    header->addWidget(logoLabel_);

    auto* titleColumn = new QVBoxLayout();
    titleColumn->setSpacing(2);
    titleLabel_ = new QLabel(root);
    titleLabel_->setObjectName(QStringLiteral("title"));
    subtitleLabel_ = new QLabel(root);
    subtitleLabel_->setObjectName(QStringLiteral("subtitle"));
    titleColumn->addWidget(titleLabel_);
    titleColumn->addWidget(subtitleLabel_);
    header->addLayout(titleColumn);
    header->addStretch(1);

    languageLabel_ = new QLabel(root);
    languageLabel_->setObjectName(QStringLiteral("fieldLabel"));
    languageCombo_ = new QComboBox(root);
    languageCombo_->setObjectName(QStringLiteral("languageCombo"));
    languageCombo_->setFixedWidth(128);
    languageCombo_->setMinimumHeight(34);
    connect(languageCombo_, QOverload<int>::of(&QComboBox::currentIndexChanged), this,
            &MainWindow::onLanguageChanged);
    header->addWidget(languageLabel_);
    header->addWidget(languageCombo_);
    rootLayout->addLayout(header);

    // ---- Main card --------------------------------------------------------
    auto* card = new QFrame(root);
    card->setObjectName(QStringLiteral("card"));
    auto* cardLayout = new QVBoxLayout(card);
    cardLayout->setContentsMargins(20, 18, 20, 18);
    cardLayout->setSpacing(12);

    auto* seedRow = new QHBoxLayout();
    seedRow->setSpacing(10);
    seedLabel_ = new QLabel(card);
    seedLabel_->setObjectName(QStringLiteral("fieldLabel"));
    seedEdit_ = new QLineEdit(card);
    seedEdit_->setObjectName(QStringLiteral("seedEdit"));
    seedEdit_->setMinimumHeight(40);
    seedEdit_->setClearButtonEnabled(true);
    connect(seedEdit_, &QLineEdit::returnPressed, this, &MainWindow::onStartClicked);
    connect(seedEdit_, &QLineEdit::textEdited, this, [this](const QString&) {
        if (errorKey_ == QStringLiteral("error.invalidSeed")) {
            errorKey_.clear();
            refreshError();
        }
    });
    startButton_ = new QPushButton(card);
    startButton_->setObjectName(QStringLiteral("primaryButton"));
    startButton_->setMinimumHeight(40);
    startButton_->setMinimumWidth(116);
    startButton_->setAutoDefault(false);
    connect(startButton_, &QPushButton::clicked, this, &MainWindow::onStartClicked);
    stopButton_ = new QPushButton(card);
    stopButton_->setObjectName(QStringLiteral("secondaryButton"));
    stopButton_->setMinimumHeight(40);
    stopButton_->setMinimumWidth(76);
    stopButton_->setAutoDefault(false);
    connect(stopButton_, &QPushButton::clicked, this, &MainWindow::onStopClicked);
    seedRow->addWidget(seedLabel_);
    seedRow->addWidget(seedEdit_, 1);
    seedRow->addWidget(startButton_);
    seedRow->addWidget(stopButton_);
    cardLayout->addLayout(seedRow);

    scopeLabel_ = new QLabel(card);
    scopeLabel_->setObjectName(QStringLiteral("hint"));
    scopeLabel_->setWordWrap(true);
    cardLayout->addWidget(scopeLabel_);

    errorLabel_ = new QLabel(card);
    errorLabel_->setObjectName(QStringLiteral("errorLabel"));
    errorLabel_->setWordWrap(true);
    errorLabel_->setVisible(false);
    cardLayout->addWidget(errorLabel_);

    progressBar_ = new QProgressBar(card);
    progressBar_->setObjectName(QStringLiteral("progressBar"));
    progressBar_->setRange(0, 1000);
    progressBar_->setValue(0);
    progressBar_->setFormat(QStringLiteral("%p%"));
    progressBar_->setTextVisible(true);
    progressBar_->setFixedHeight(22);
    cardLayout->addWidget(progressBar_);

    statusLabel_ = new QLabel(card);
    statusLabel_->setObjectName(QStringLiteral("statusLabel"));
    statusLabel_->setWordWrap(true);
    cardLayout->addWidget(statusLabel_);

    auto* resultsHeader = new QHBoxLayout();
    resultsHeader->setSpacing(8);
    resultsTitleLabel_ = new QLabel(card);
    resultsTitleLabel_->setObjectName(QStringLiteral("sectionTitle"));
    countLabel_ = new QLabel(card);
    countLabel_->setObjectName(QStringLiteral("countPill"));
    sortHintLabel_ = new QLabel(card);
    sortHintLabel_->setObjectName(QStringLiteral("sortHint"));
    resultsHeader->addWidget(resultsTitleLabel_);
    resultsHeader->addWidget(countLabel_);
    resultsHeader->addStretch(1);
    resultsHeader->addWidget(sortHintLabel_);
    cardLayout->addLayout(resultsHeader);

    resultStack_ = new QStackedWidget(card);
    resultStack_->setMinimumHeight(300);

    auto* emptyPage = new QWidget(resultStack_);
    auto* emptyLayout = new QVBoxLayout(emptyPage);
    emptyLayout->setContentsMargins(20, 20, 20, 20);
    emptyLabel_ = new QLabel(emptyPage);
    emptyLabel_->setObjectName(QStringLiteral("emptyState"));
    emptyLabel_->setAlignment(Qt::AlignCenter);
    emptyLabel_->setWordWrap(true);
    emptyLayout->addWidget(emptyLabel_, 1);
    resultStack_->addWidget(emptyPage);

    table_ = new QTableWidget(0, 5, resultStack_);
    table_->setObjectName(QStringLiteral("resultsTable"));
    table_->verticalHeader()->setVisible(false);
    table_->horizontalHeader()->setHighlightSections(false);
    table_->horizontalHeader()->setSectionsClickable(false);
    table_->horizontalHeader()->setFixedHeight(40);
    table_->horizontalHeader()->setSectionResizeMode(QHeaderView::Fixed);
    table_->horizontalHeader()->setSectionResizeMode(4, QHeaderView::Stretch);
    table_->setColumnWidth(0, 52);
    table_->setColumnWidth(1, 100);
    table_->setColumnWidth(2, 128);
    table_->setColumnWidth(3, 128);
    table_->verticalHeader()->setDefaultSectionSize(38);
    table_->setEditTriggers(QAbstractItemView::NoEditTriggers);
    table_->setSelectionBehavior(QAbstractItemView::SelectRows);
    table_->setSelectionMode(QAbstractItemView::SingleSelection);
    table_->setShowGrid(false);
    table_->setAlternatingRowColors(true);
    table_->setSortingEnabled(false);
    table_->setWordWrap(false);
    table_->setFocusPolicy(Qt::StrongFocus);
    resultStack_->addWidget(table_);
    resultStack_->setCurrentIndex(0);
    cardLayout->addWidget(resultStack_, 1);

    noteLabel_ = new QLabel(card);
    noteLabel_->setObjectName(QStringLiteral("note"));
    noteLabel_->setWordWrap(true);
    cardLayout->addWidget(noteLabel_);

    rootLayout->addWidget(card, 1);

    footerLabel_ = new QLabel(root);
    footerLabel_->setObjectName(QStringLiteral("footer"));
    rootLayout->addWidget(footerLabel_);

    setCentralWidget(root);

    const QIcon icon(QStringLiteral(":/app.png"));
    if (!icon.isNull()) setWindowIcon(icon);
}

void MainWindow::populateLanguageCombo() {
    if (!languageCombo_) return;
    const QSignalBlocker blocker(languageCombo_);
    languageCombo_->clear();
    int selected = 0;
    const QStringList locales = I18n::availableLocales();
    for (int i = 0; i < locales.size(); ++i) {
        const QString& code = locales.at(i);
        languageCombo_->addItem(I18n::t(QStringLiteral("language.") + code), code);
        if (code == I18n::instance().currentLocale()) selected = i;
    }
    languageCombo_->setCurrentIndex(selected);
}

void MainWindow::retranslateUi() {
    setWindowTitle(uiText("app.windowTitle"));
    titleLabel_->setText(uiText("app.title"));
    subtitleLabel_->setText(uiText("app.subtitle"));
    languageLabel_->setText(uiText("language.label"));
    populateLanguageCombo();

    seedLabel_->setText(uiText("seed.label"));
    seedEdit_->setPlaceholderText(uiText("seed.placeholder"));
    startButton_->setText(uiText("button.start"));
    stopButton_->setText(uiText("button.stop"));

    const SearchConfig cfg = defaultSearchConfig();
    scopeLabel_->setText(uiText("scope.summary")
                             .arg(cfg.regionMinX)
                             .arg(cfg.regionMaxX)
                             .arg(cfg.lowYThreshold));

    table_->setHorizontalHeaderLabels({uiText("results.header.index"), uiText("results.header.y"),
                                       uiText("results.header.x"), uiText("results.header.z"),
                                       uiText("results.header.tp")});
    resultsTitleLabel_->setText(uiText("results.title"));
    sortHintLabel_->setText(uiText("results.sortHint"));
    noteLabel_->setText(uiText("note.approx"));
    footerLabel_->setText(uiText("footer.credit").arg(QString::fromUtf8(kAppVersion)));

    refreshError();
    refreshButtons();
    refreshProgress();
    refreshStatus();
    refreshCount();
    refreshEmptyState();
}

void MainWindow::refreshError() {
    if (!errorLabel_) return;
    if (errorKey_.isEmpty()) {
        errorLabel_->clear();
        errorLabel_->setVisible(false);
        return;
    }
    errorLabel_->setText(uiText(errorKey_.toUtf8().constData()));
    errorLabel_->setVisible(true);
}

void MainWindow::refreshButtons() {
    const bool busy = (state_ == UiState::Running || state_ == UiState::Cancelling);
    if (seedEdit_) seedEdit_->setEnabled(!busy);
    if (startButton_) startButton_->setEnabled(!busy);
    if (stopButton_) stopButton_->setEnabled(state_ == UiState::Running);
    if (startButton_) startButton_->setDefault(!busy);
}

void MainWindow::refreshProgress() {
    if (!progressBar_) return;
    int value = 0;
    if (state_ == UiState::Completed) {
        value = 1000;
    } else if (lastProgress_.totalRegions > 0) {
        const double fraction = static_cast<double>(lastProgress_.processedRegions) /
                                static_cast<double>(lastProgress_.totalRegions);
        value = static_cast<int>(std::lround(std::clamp(fraction, 0.0, 1.0) * 1000.0));
    }
    progressBar_->setValue(value);
}

void MainWindow::refreshStatus() {
    if (!statusLabel_) return;
    const SearchConfig cfg = defaultSearchConfig();
    const int threshold = activeConfig_.lowYThreshold != 0 ? activeConfig_.lowYThreshold
                                                            : cfg.lowYThreshold;
    switch (state_) {
        case UiState::Idle:
            statusLabel_->setText(uiText("status.ready"));
            break;
        case UiState::Running: {
            const double pct = lastProgress_.totalRegions > 0
                                   ? 100.0 * static_cast<double>(lastProgress_.processedRegions) /
                                         static_cast<double>(lastProgress_.totalRegions)
                                   : 0.0;
            statusLabel_->setText(uiText("status.searching")
                                      .arg(QString::number(pct, 'f', 1))
                                      .arg(lastProgress_.processedRegions)
                                      .arg(lastProgress_.totalRegions)
                                      .arg(lastProgress_.hits));
            break;
        }
        case UiState::Cancelling:
            statusLabel_->setText(uiText("status.cancelling"));
            break;
        case UiState::Completed:
            if (!hits_.empty()) {
                statusLabel_->setText(
                    uiText("status.completed").arg(hits_.size()).arg(threshold));
            } else {
                statusLabel_->setText(uiText("status.noHits").arg(threshold));
            }
            break;
        case UiState::Cancelled:
            statusLabel_->setText(uiText("status.cancelled")
                                      .arg(lastProgress_.processedRegions)
                                      .arg(lastProgress_.totalRegions)
                                      .arg(hits_.size()));
            break;
        case UiState::Failed:
            statusLabel_->setText(errorKey_.isEmpty() ? uiText("status.failed")
                                                       : uiText(errorKey_.toUtf8().constData()));
            break;
    }
}

void MainWindow::refreshCount() {
    if (!countLabel_) return;
    int count = static_cast<int>(hits_.size());
    if (state_ == UiState::Running || state_ == UiState::Cancelling) {
        count = lastProgress_.hits;
    }
    countLabel_->setText(uiText("results.count").arg(count));
}

void MainWindow::refreshEmptyState() {
    if (!resultStack_ || !emptyLabel_) return;
    if (!hits_.empty()) {
        resultStack_->setCurrentIndex(1);
        return;
    }
    resultStack_->setCurrentIndex(0);
    switch (state_) {
        case UiState::Idle:
            emptyLabel_->setText(uiText("results.empty.idle"));
            break;
        case UiState::Running:
        case UiState::Cancelling:
            emptyLabel_->setText(uiText("results.empty.searching"));
            break;
        case UiState::Completed:
            emptyLabel_->setText(uiText("results.empty.noHits"));
            break;
        case UiState::Cancelled:
            emptyLabel_->setText(uiText("results.empty.cancelled"));
            break;
        case UiState::Failed:
            emptyLabel_->setText(uiText("results.empty.failed"));
            break;
    }
}

void MainWindow::rebuildTable() {
    if (!table_) return;
    table_->setSortingEnabled(false);
    table_->clearContents();
    table_->setRowCount(static_cast<int>(hits_.size()));

    QFont yFont = table_->font();
    yFont.setBold(true);
    const QFont monoFont = QFontDatabase::systemFont(QFontDatabase::FixedFont);
    const QColor amber(QStringLiteral("#E8B15B"));
    const QColor ink(QStringLiteral("#E8F0E9"));

    for (int row = 0; row < static_cast<int>(hits_.size()); ++row) {
        const SearchHit& hit = hits_[static_cast<std::size_t>(row)];
        QTableWidgetItem* indexItem = centeredItem(QString::number(row + 1));
        QTableWidgetItem* yItem = centeredItem(QString::number(hit.approxY));
        yItem->setFont(yFont);
        yItem->setForeground(amber);
        QTableWidgetItem* xItem = centeredItem(QString::number(hit.x));
        QTableWidgetItem* zItem = centeredItem(QString::number(hit.z));
        auto* tpItem = new QTableWidgetItem(QString::fromStdString(tpCommand(hit)));
        tpItem->setTextAlignment(Qt::AlignLeft | Qt::AlignVCenter);
        tpItem->setFlags(Qt::ItemIsSelectable | Qt::ItemIsEnabled);
        tpItem->setFont(monoFont);
        tpItem->setForeground(ink);

        table_->setItem(row, 0, indexItem);
        table_->setItem(row, 1, yItem);
        table_->setItem(row, 2, xItem);
        table_->setItem(row, 3, zItem);
        table_->setItem(row, 4, tpItem);
    }
}

void MainWindow::resetForNewSearch() {
    errorKey_.clear();
    hits_.clear();
    lastProgress_ = SearchProgress{};
    lastProgress_.totalRegions = regionCount(activeConfig_);
    table_->clearContents();
    table_->setRowCount(0);
    state_ = UiState::Running;
}

void MainWindow::onStartClicked() {
    if (state_ == UiState::Running || state_ == UiState::Cancelling) return;

    std::int64_t seed = 0;
    const QString text = seedEdit_->text();
    if (!parseSeed(text.toStdString(), seed)) {
        // Never leave a previous seed's results on screen under a new, invalid
        // seed value: clear them before showing the validation error.
        hits_.clear();
        lastProgress_ = SearchProgress{};
        state_ = UiState::Idle;
        table_->clearContents();
        table_->setRowCount(0);
        errorKey_ = QStringLiteral("error.invalidSeed");
        refreshError();
        refreshButtons();
        refreshProgress();
        refreshStatus();
        refreshCount();
        refreshEmptyState();
        seedEdit_->setFocus();
        seedEdit_->selectAll();
        return;
    }

    activeConfig_ = defaultSearchConfig();
    activeConfig_.seed = seed;

    resetForNewSearch();
    refreshError();
    refreshButtons();
    refreshProgress();
    refreshStatus();
    refreshCount();
    refreshEmptyState();

    pollTimer_.start();
    if (!job_.start(activeConfig_)) {
        finishWithStartFailure();
    }
}

void MainWindow::finishWithStartFailure() {
    pollTimer_.stop();
    state_ = UiState::Failed;
    errorKey_ = QStringLiteral("error.startFailed");
    refreshError();
    refreshButtons();
    refreshProgress();
    refreshStatus();
    refreshCount();
    refreshEmptyState();
}

void MainWindow::onStopClicked() {
    if (state_ != UiState::Running) return;
    state_ = UiState::Cancelling;
    job_.requestCancel();
    refreshButtons();
    refreshStatus();
    refreshEmptyState();
}

void MainWindow::pollJob() {
    if (state_ != UiState::Running && state_ != UiState::Cancelling) return;
    if (job_.isFinished()) {
        handleFinished();
        return;
    }
    lastProgress_ = job_.progress();
    refreshProgress();
    refreshStatus();
    refreshCount();
    refreshEmptyState();
}

void MainWindow::handleFinished() {
    pollTimer_.stop();
    job_.wait();
    SearchOutcome outcome = job_.takeOutcome();
    lastProgress_ = outcome.progress;
    hits_ = std::move(outcome.hits);

    if (outcome.error != SearchError::None) {
        state_ = UiState::Failed;
        errorKey_ = outcome.error == SearchError::InitializationFailed
                        ? QStringLiteral("error.init")
                        : QStringLiteral("error.internal");
        hits_.clear();
    } else if (outcome.cancelled) {
        state_ = UiState::Cancelled;
        errorKey_.clear();
    } else {
        state_ = UiState::Completed;
        errorKey_.clear();
    }

    rebuildTable();
    refreshError();
    refreshButtons();
    refreshProgress();
    refreshStatus();
    refreshCount();
    refreshEmptyState();
}

void MainWindow::onLanguageChanged(int index) {
    if (index < 0 || !languageCombo_) return;
    const QString locale = languageCombo_->itemData(index).toString();
    if (locale.isEmpty() || locale == I18n::instance().currentLocale()) return;
    if (I18n::instance().load(locale)) {
        if (errorKey_ == QStringLiteral("error.translation")) errorKey_.clear();
        retranslateUi();
    } else {
        errorKey_ = QStringLiteral("error.translation");
        refreshError();
        // Roll the visible selection back to the language that is still loaded.
        populateLanguageCombo();
    }
}

void MainWindow::closeEvent(QCloseEvent* event) {
    pollTimer_.stop();
    if (state_ == UiState::Running || state_ == UiState::Cancelling) {
        job_.requestCancel();
        job_.wait();
    }
    QMainWindow::closeEvent(event);
}

}  // namespace lywh
