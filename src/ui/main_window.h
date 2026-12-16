#pragma once

#include <QMainWindow>
#include <QString>
#include <QTimer>
#include <vector>

#include "app/search_job.h"

class QCloseEvent;
class QComboBox;
class QLabel;
class QLineEdit;
class QProgressBar;
class QPushButton;
class QStackedWidget;
class QTableWidget;

namespace lywh {

/// v0.1 minimal window: seed -> start -> progress -> sorted results.
/// UI code only depends on the app layer (SearchJob) and its value types; it
/// never includes world-generation or search-engine internals.
class MainWindow final : public QMainWindow {
    Q_OBJECT

public:
    explicit MainWindow(QWidget* parent = nullptr);
    ~MainWindow() override;

protected:
    void closeEvent(QCloseEvent* event) override;

private slots:
    void onStartClicked();
    void onStopClicked();
    void pollJob();
    void onLanguageChanged(int index);

private:
    enum class UiState { Idle, Running, Cancelling, Completed, Cancelled, Failed };

    void buildUi();
    void populateLanguageCombo();
    void retranslateUi();
    void refreshError();
    void refreshButtons();
    void refreshProgress();
    void refreshStatus();
    void refreshCount();
    void refreshEmptyState();
    void rebuildTable();
    void handleFinished();
    void resetForNewSearch();
    void finishWithStartFailure();

    QLabel* logoLabel_ = nullptr;
    QLabel* titleLabel_ = nullptr;
    QLabel* subtitleLabel_ = nullptr;
    QLabel* languageLabel_ = nullptr;
    QComboBox* languageCombo_ = nullptr;

    QLabel* seedLabel_ = nullptr;
    QLineEdit* seedEdit_ = nullptr;
    QPushButton* startButton_ = nullptr;
    QPushButton* stopButton_ = nullptr;
    QLabel* scopeLabel_ = nullptr;
    QLabel* errorLabel_ = nullptr;
    QProgressBar* progressBar_ = nullptr;
    QLabel* statusLabel_ = nullptr;

    QLabel* resultsTitleLabel_ = nullptr;
    QLabel* countLabel_ = nullptr;
    QLabel* sortHintLabel_ = nullptr;
    QStackedWidget* resultStack_ = nullptr;
    QLabel* emptyLabel_ = nullptr;
    QTableWidget* table_ = nullptr;
    QLabel* noteLabel_ = nullptr;
    QLabel* footerLabel_ = nullptr;

    SearchJob job_;
    QTimer pollTimer_;
    UiState state_ = UiState::Idle;
    SearchProgress lastProgress_;
    std::vector<SearchHit> hits_;
    SearchConfig activeConfig_;
    QString errorKey_;
};

}  // namespace lywh
