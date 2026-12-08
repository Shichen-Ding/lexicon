#include "backend.h"

#include <QCoreApplication>
#include <QCryptographicHash>
#include <QJsonArray>
#include <QTemporaryDir>
#include <memory>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QLocale>
#include <QProcessEnvironment>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QSysInfo>
#include <QVersionNumber>
#include <utility>

#ifdef Q_OS_WIN
#include <qt_windows.h>
#endif

namespace {
const QString repositoryName = QStringLiteral("lexicon-notebook");

QJsonObject indexNotebook(const QJsonArray &entries)
{
    QJsonObject index;
    for (const auto &value : entries) {
        const auto entry = value.toObject();
        index.insert(entry.value("word").toString().simplified().toCaseFolded(), entry);
    }
    return index;
}
QProcessEnvironment gitHubEnvironment()
{
    auto env = QProcessEnvironment::systemEnvironment();
    env.insert("GH_PROMPT_DISABLED", "1");
    env.insert("NO_COLOR", "1");
    env.insert("GH_HOST", "github.com");
    env.remove("GH_DEBUG");
    env.remove("GH_FORCE_TTY");
    env.remove("GH_ENTERPRISE_TOKEN");
    env.remove("GITHUB_ENTERPRISE_TOKEN");
    env.remove("GH_TOKEN");
    env.remove("GITHUB_TOKEN");
    return env;
}

QString gitHubExecutable([[maybe_unused]] const QProcessEnvironment &env)
{
    auto executable = QStandardPaths::findExecutable("gh");
#ifdef Q_OS_WIN
    const QString bundled = QCoreApplication::applicationDirPath() + "/tools/github-cli/bin/gh.exe";
    if (QFileInfo(bundled).isFile())
        executable = bundled;
#elif defined(Q_OS_LINUX)
    if (executable.endsWith("/mise/shims/gh")) {
        auto paths = env.value("PATH").split(QDir::listSeparator(), Qt::SkipEmptyParts);
        paths.removeAll(QFileInfo(executable).absolutePath());
        const auto installed = paths.isEmpty() ? QString{} : QStandardPaths::findExecutable("gh", paths);
        if (!installed.isEmpty())
            return installed;

        // Desktop launchers can inherit the shim without mise's activated tool paths.
        const QDir shimDirectory(QFileInfo(executable).absolutePath());
        for (const auto &alias : {QStringLiteral("global"), QStringLiteral("latest")}) {
            const QDir tool(shimDirectory.absoluteFilePath("../installs/gh/" + alias));
            QStringList candidates{tool.filePath("bin/gh"), tool.filePath("gh")};
            for (const auto &directory : tool.entryList(QDir::Dirs | QDir::NoDotAndDotDot))
                candidates.append(tool.filePath(directory + "/bin/gh"));
            for (const auto &candidate : candidates) {
                const QFileInfo file(candidate);
                if (file.isFile() && file.isExecutable())
                    return QDir::cleanPath(candidate);
            }
        }
    }
#endif
    return executable.isEmpty() ? QStringLiteral("gh") : executable;
}

}

Backend::~Backend()
{
    if (m_releaseCheck && m_releaseCheck->state() != QProcess::NotRunning) {
        m_releaseCheck->disconnect(this);
        m_releaseCheck->kill();
        m_releaseCheck->waitForFinished();
    }
    if (m_updateProcess && m_updateProcess->state() != QProcess::NotRunning) {
        m_updateProcess->disconnect(this);
        m_updateProcess->kill();
        m_updateProcess->waitForFinished();
    }
    m_gitHub.disconnect(this);
    if (m_gitHub.state() != QProcess::NotRunning) {
        m_gitHub.kill();
        m_gitHub.waitForFinished();
    }
}

void Backend::setAutomaticUpdates(bool enabled)
{
    if (m_automaticUpdates == enabled)
        return;
    m_automaticUpdates = enabled;
    saveState();
    emit automaticUpdatesChanged();
    if (enabled)
        checkForUpdates(false);
}

bool Backend::preferUpdateMirror() const
{
    const QSettings settings(m_stateDirectory + "/updates.ini", QSettings::IniFormat);
    return settings.value("preferMirror", false).toBool();
}

void Backend::setPreferUpdateMirror(bool enabled)
{
    QSettings settings(m_stateDirectory + "/updates.ini", QSettings::IniFormat);
    if (settings.value("preferMirror", false).toBool() == enabled)
        return;
    settings.setValue("preferMirror", enabled);
    settings.sync();
    emit preferUpdateMirrorChanged();
}

void Backend::loadWhatsNew()
{
    QFile file(m_stateDirectory + "/update-notes.json");
    if (!file.open(QIODevice::ReadOnly))
        return;
    const auto release = QJsonDocument::fromJson(file.readAll()).object();
    if (release.value("version").toString() != QCoreApplication::applicationVersion())
        return;
    m_whatsNew = release.value("notes").toString().trimmed();
    if (m_whatsNew.isEmpty())
        m_whatsNew = tr("Lexicon is up to date.");
}

void Backend::dismissWhatsNew()
{
    QFile::remove(m_stateDirectory + "/update-notes.json");
}

void Backend::saveUpdateNotes()
{
    if (!QDir().mkpath(m_stateDirectory))
        return;
    QSaveFile file(m_stateDirectory + "/update-notes.json");
    if (!file.open(QIODevice::WriteOnly))
        return;
    const auto data = QJsonDocument(QJsonObject{{"version", m_updateVersion}, {"notes", m_updateNotes}})
        .toJson(QJsonDocument::Compact);
    if (file.write(data) == data.size())
        file.commit();
}

void Backend::checkForUpdates(bool manual)
{
    if (m_releaseCheck || installingUpdate() || updatePending())
        return;

    auto *process = new QProcess(this);
    m_releaseCheck = process;
    process->setProcessEnvironment(gitHubEnvironment());
#ifdef Q_OS_WIN
    process->setCreateProcessArgumentsModifier([](QProcess::CreateProcessArguments *args) {
        args->flags |= CREATE_NO_WINDOW;
    });
#endif
    m_updateStatus = tr("Checking for updates…");
    emit updateCheckChanged();

    const auto complete = [this, process, manual](bool ok) {
        m_releaseCheck = nullptr;
        process->deleteLater();
        const auto release = QJsonDocument::fromJson(process->readAllStandardOutput()).object();
        m_updateAsset = {};
        const QString tag = release.value("tag_name").toString();
        static const QRegularExpression versionTag(QStringLiteral(R"(\Av([0-9]+\.[0-9]+\.[0-9]+)\z)"));
        const auto match = versionTag.match(tag);
        const auto installed = QVersionNumber::fromString(QCoreApplication::applicationVersion());
        const auto available = QVersionNumber::fromString(match.captured(1));
        if (!ok) {
            m_updateStatus = tr("Could not check for updates. Sign in to GitHub with access to the Lexicon repository and try again.");
        } else if (available.isNull() || installed.isNull()
                   || release.value("draft").toBool() || release.value("prerelease").toBool()) {
            m_updateStatus = tr("No stable update information was available.");
        } else if (available <= installed) {
            m_updateStatus = tr("Lexicon is up to date.");
        } else {
            QString assetName;
#ifdef Q_OS_WIN
            assetName = "Lexicon-Windows-x64.zip";
#elif defined(Q_OS_LINUX)
            if (QSysInfo::currentCpuArchitecture() == "x86_64")
                assetName = QStringLiteral("lexicon-%1-1-x86_64.pkg.tar.zst").arg(available.toString());
#endif
            static const QRegularExpression checksum(QStringLiteral(R"(\Asha256:[a-f0-9]{64}\z)"));
            for (const auto &value : release.value("assets").toArray()) {
                const auto asset = value.toObject();
                if (!assetName.isEmpty() && asset.value("name") == assetName
                    && asset.value("id").toInteger() > 0 && asset.value("size").toInteger() > 0
                    && checksum.match(asset.value("digest").toString()).hasMatch()) {
                    m_updateAsset = asset;
                    break;
                }
            }
            m_updateVersion = available.toString();
            m_updateNotes = release.value("body").toString().left(32000)
                .section(QRegularExpression(QStringLiteral(R"(\n[ \t]*#{1,6} Downloads[ \t]*(?:\r?\n|$))"),
                                            QRegularExpression::CaseInsensitiveOption), 0, 0);
            bool canInstallInBackground = canInstallUpdate();
#ifdef Q_OS_LINUX
            canInstallInBackground = canInstallInBackground
                && QCoreApplication::applicationFilePath() != QStringLiteral("/usr/bin/lexicon")
                && QFileInfo(QCoreApplication::applicationDirPath()).isWritable();
#endif
            if (!manual && automaticUpdates() && canInstallInBackground) {
                installUpdate(true, preferUpdateMirror());
                return;
            }
            m_updateStatus = tr("Lexicon %1 is available.").arg(available.toString());
            if (manual || m_lastOfferedUpdate != tag) {
                m_lastOfferedUpdate = tag;
                emit updateAvailable(available.toString(),
                    QStringLiteral("https://github.com/Shichen-Ding/lexicon/releases/tag/") + tag);
            }
        }
        emit updateCheckChanged();
    };
    connect(process, &QProcess::finished, this, [complete](int exitCode, QProcess::ExitStatus status) {
        complete(exitCode == 0 && status == QProcess::NormalExit);
    });
    connect(process, &QProcess::errorOccurred, this, [complete](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            complete(false);
    });
    QTimer::singleShot(15000, process, [process] {
        if (process->state() != QProcess::NotRunning)
            process->kill();
    });
    process->start(gitHubExecutable(process->processEnvironment()),
                   {"api", "--hostname", "github.com", "repos/Shichen-Ding/lexicon/releases/latest"});
}

void Backend::runUpdateProcess(const QString &program, const QStringList &arguments, int timeout,
                               std::function<void(bool, const QByteArray &)> done, const QString &outputPath)
{
    auto *process = new QProcess(this);
    m_updateProcess = process;
    process->setProcessEnvironment(gitHubEnvironment());
#ifdef Q_OS_WIN
    process->setCreateProcessArgumentsModifier([](QProcess::CreateProcessArguments *args) {
        args->flags |= CREATE_NO_WINDOW;
    });
#endif
    if (!outputPath.isEmpty()) {
        process->setStandardOutputFile(outputPath);
        auto *progressTimer = new QTimer(process);
        progressTimer->setInterval(150);
        connect(progressTimer, &QTimer::timeout, this, [this, outputPath] {
            const auto bytes = qMin(QFileInfo(outputPath).size(), m_updateTotalBytes);
            if (bytes == m_updateBytes)
                return;
            m_updateBytes = bytes;
            emit updateCheckChanged();
        });
        connect(process, &QProcess::started, progressTimer, qOverload<>(&QTimer::start));
        connect(process, &QProcess::finished, progressTimer, &QTimer::stop);
    }
    const auto complete = [this, process, done = std::move(done)](bool ok) {
        m_updateProcess = nullptr;
        process->deleteLater();
        done(ok, process->readAllStandardOutput());
    };
    connect(process, &QProcess::finished, this, [complete](int code, QProcess::ExitStatus status) {
        complete(code == 0 && status == QProcess::NormalExit);
    });
    connect(process, &QProcess::errorOccurred, this, [complete](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            complete(false);
    });
    QTimer::singleShot(timeout, process, [process] {
        if (process->state() != QProcess::NotRunning)
            process->kill();
    });
    process->start(program, arguments);
}

double Backend::updateProgress() const
{
    return m_updateTotalBytes > 0 ? double(m_updateBytes) / m_updateTotalBytes : -1;
}

QString Backend::updateDetail() const
{
    if (m_updateTotalBytes <= 0)
        return m_updateDetail;
    const QLocale locale;
    return tr("%1 of %2 downloaded").arg(locale.formattedDataSize(m_updateBytes),
                                         locale.formattedDataSize(m_updateTotalBytes));
}

void Backend::updateFailed(const QString &message)
{
    m_installingUpdate = false;
    m_updateTotalBytes = 0;
    m_updateDetail.clear();
    m_updateStatus = message;
    emit updateCheckChanged();
}

void Backend::restartAfterUpdate()
{
    if (QProcess::startDetached(QCoreApplication::applicationFilePath()))
        QCoreApplication::quit();
    else
        updateFailed(tr("The update was installed. Close and reopen Lexicon to use it."));
}

void Backend::finishBackgroundUpdate(const QString &version)
{
    m_pendingUpdateVersion = version;
    m_installingUpdate = false;
    m_updateTotalBytes = 0;
    m_updateDetail.clear();
    m_updateAsset = {};
    m_updateStatus = tr("Lexicon %1 will be ready the next time you open it.").arg(version);
    emit updateCheckChanged();
}

void Backend::installUpdate(bool background, bool useMirror)
{
    if (!canInstallUpdate() || checkingForUpdates() || installingUpdate())
        return;

    const auto asset = m_updateAsset;
    QString program;
    QStringList arguments;
    if (useMirror) {
#ifdef Q_OS_WIN
        const auto curl = QDir(qEnvironmentVariable("SystemRoot")).filePath("System32/curl.exe");
        program = QFileInfo(curl).isExecutable() ? curl : QString{};
#else
        program = QStandardPaths::findExecutable("curl");
#endif
        if (program.isEmpty()) {
            updateFailed(tr("Could not find curl for the mirror download. Choose GitHub to try the direct download."));
            return;
        }
        const auto url = QStringLiteral("https://gh-proxy.com/https://github.com/Shichen-Ding/lexicon/releases/download/v%1/%2")
            .arg(m_updateVersion, asset.value("name").toString());
        arguments = {"--disable", "--fail", "--silent", "--show-error", "--location", "--proto", "=https",
                     "--proto-redir", "=https", "--connect-timeout", "20", "--max-time", "175",
                     "--max-filesize", QString::number(asset.value("size").toInteger()), url};
    } else {
        program = gitHubExecutable(gitHubEnvironment());
        const auto endpoint = QStringLiteral("repos/Shichen-Ding/lexicon/releases/assets/%1")
            .arg(asset.value("id").toInteger());
        arguments = {"api", "--hostname", "github.com", "-H", "Accept: application/octet-stream", endpoint};
    }

    const auto staging = std::make_shared<QTemporaryDir>();
    if (!staging->isValid()) {
        updateFailed(tr("Could not create a folder for the update."));
        return;
    }
#ifdef Q_OS_WIN
    const QString package = staging->filePath("update.zip");
#else
    const QString package = staging->filePath(m_updateAsset.value("name").toString());
#endif
    const QString application = QCoreApplication::applicationFilePath();
    m_installingUpdate = true;
    m_updateBytes = 0;
    m_updateTotalBytes = asset.value("size").toInteger();
    m_updateStatus = useMirror ? tr("Downloading Lexicon %1 via GH-Proxy…").arg(m_updateVersion)
                               : tr("Downloading Lexicon %1…").arg(m_updateVersion);
    m_updateDetail.clear();
    emit updateCheckChanged();

    runUpdateProcess(program, arguments, 180000,
        [this, staging, package, asset, application, background, useMirror](bool downloaded, const QByteArray &) {
            if (!downloaded) {
                updateFailed(useMirror ? tr("GH-Proxy could not download the update. Try again or switch to GitHub.")
                                       : tr("The update could not be downloaded. Try again or select GH-Proxy."));
                return;
            }
            m_updateTotalBytes = 0;
            m_updateStatus = tr("Verifying the download…");
            m_updateDetail = tr("Checking the package size and SHA-256 checksum.");
            emit updateCheckChanged();
            QFile file(package);
            QCryptographicHash digest(QCryptographicHash::Sha256);
            if (!file.open(QIODevice::ReadOnly)
                || file.size() != asset.value("size").toInteger() || !digest.addData(&file)
                || QStringLiteral("sha256:") + QString::fromLatin1(digest.result().toHex())
                    != asset.value("digest").toString()) {
                updateFailed(tr("The update download could not be verified. Try again."));
                return;
            }
            file.close();
            if (background && !automaticUpdates()) {
                updateFailed(tr("Background updates are off."));
                return;
            }

#ifdef Q_OS_WIN
            m_updateStatus = tr("Preparing the Windows installer…");
            m_updateDetail = background ? tr("Installation will continue after you close Lexicon.")
                                        : tr("Lexicon will close and restart to finish the installation.");
            emit updateCheckChanged();
            const QString script = staging->filePath("install-update.ps1");
            QFile source(":/install-update.ps1");
            QFile installer(script);
            if (!source.open(QIODevice::ReadOnly) || !installer.open(QIODevice::WriteOnly)) {
                updateFailed(tr("Could not prepare the Windows updater."));
                return;
            }
            const auto contents = source.readAll();
            if (contents.isEmpty() || installer.write(contents) != contents.size() || !installer.flush()) {
                updateFailed(tr("Could not prepare the Windows updater."));
                return;
            }
            installer.close();
            const auto powershell = QDir(qEnvironmentVariable("SystemRoot"))
                .filePath("System32/WindowsPowerShell/v1.0/powershell.exe");
            QStringList arguments{
                "-NoProfile", "-NonInteractive", "-WindowStyle", "Hidden", "-ExecutionPolicy", "Bypass",
                "-File", QDir::toNativeSeparators(script), "-Staging", QDir::toNativeSeparators(staging->path()),
                "-Application", QDir::toNativeSeparators(application),
                "-LexiconPid", QString::number(QCoreApplication::applicationPid())
            };
            if (background) {
                arguments << "-Background" << "-Quiet" << "-SettingsFile"
                          << QDir::toNativeSeparators(m_stateDirectory + "/state.json");
            }
            saveUpdateNotes();
            if (!QProcess::startDetached(powershell, arguments, staging->path())) {
                updateFailed(tr("Could not start the Windows updater."));
                return;
            }
            staging->setAutoRemove(false);
            if (background)
                finishBackgroundUpdate(m_updateVersion);
            else
                QCoreApplication::quit();
#elif defined(Q_OS_LINUX)
            m_updateStatus = tr("Installing the update…");
            m_updateDetail = application == "/usr/bin/lexicon"
                ? tr("Installing the system package. Approve the authorization prompt if it appears.")
                : tr("Extracting and replacing the Lexicon executable.");
            emit updateCheckChanged();
            if (application == "/usr/bin/lexicon") {
                runUpdateProcess("/usr/bin/pkexec", {"/usr/bin/pacman", "-U", "--noconfirm", package}, 180000,
                    [this, staging](bool installed, const QByteArray &) {
                        if (installed) {
                            saveUpdateNotes();
                            restartAfterUpdate();
                        } else
                            updateFailed(tr("Package installation did not complete. Try again."));
                    });
                return;
            }

            runUpdateProcess("/usr/bin/bsdtar", {"-xOf", package, "usr/bin/lexicon"}, 30000,
                [this, staging, application, background](bool extracted, const QByteArray &binary) {
                    if (background && !automaticUpdates()) {
                        updateFailed(tr("Background updates are off."));
                        return;
                    }
                    QSaveFile replacement(application);
                    if (!extracted || !binary.startsWith("\x7f" "ELF")
                        || !replacement.open(QIODevice::WriteOnly)
                        || !replacement.setPermissions(QFileInfo(application).permissions())
                        || replacement.write(binary) != binary.size() || !replacement.commit()) {
                        updateFailed(tr("Could not replace this Lexicon installation."));
                        return;
                    }
                    saveUpdateNotes();
                    if (background)
                        finishBackgroundUpdate(m_updateVersion);
                    else
                        restartAfterUpdate();
                });
#endif
        }, package);
}

void Backend::initGitHubSync()
{
#ifdef Q_OS_WIN
    m_gitHub.setCreateProcessArgumentsModifier([](QProcess::CreateProcessArguments *args) {
        args->flags |= CREATE_NO_WINDOW;
    });
#endif
    m_syncTimer.setInterval(60000);
    m_syncAfterEdit.setSingleShot(true);
    m_syncAfterEdit.setInterval(1500);
    m_gitHubTimeout.setSingleShot(true);
    connect(&m_gitHubTimeout, &QTimer::timeout, &m_gitHub, &QProcess::kill);
    const auto sync = [this] { startGitHubSync(false); };
    connect(&m_syncTimer, &QTimer::timeout, this, sync);
    connect(&m_syncAfterEdit, &QTimer::timeout, this, sync);
    const auto scheduleSync = [this] {
        if (githubSyncEnabled())
            m_syncAfterEdit.start();
    };
    connect(this, &Backend::savedRecordsChanged, this, scheduleSync);
    connect(this, &Backend::historyChanged, this, scheduleSync);
    if (readGitHubState() && githubSyncEnabled()) {
        m_syncTimer.start();
        QTimer::singleShot(0, this, sync);
    }
}

bool Backend::readGitHubState()
{
    QFile file(m_stateDirectory + "/github-sync.json");
    if (!file.exists()) {
        m_syncState = {};
        return true;
    }
    if (!file.open(QIODevice::ReadOnly))
        return false;
    const auto document = QJsonDocument::fromJson(file.readAll());
    if (!document.isObject())
        return false;
    m_syncState = document.object();
    return true;
}

bool Backend::saveGitHubState(const QJsonObject &state)
{
    QSaveFile file(m_stateDirectory + "/github-sync.json");
    const auto data = QJsonDocument(state).toJson(QJsonDocument::Compact);
    if (!file.open(QIODevice::WriteOnly) || file.write(data) != data.size() || !file.commit())
        return false;
    m_syncState = state;
    return true;
}

void Backend::syncWithGitHub()
{
    if (githubSyncBusy())
        return;
    m_syncResolutions.clear();
    startGitHubSync(true);
}

void Backend::resolveGitHubConflict(bool keepLocal)
{
    if (m_syncConflict.isEmpty() || githubSyncBusy())
        return;
    m_syncResolutions.insert(m_syncConflict, {m_conflictLocal, m_conflictRemote, keepLocal});
    startGitHubSync(false);
}

void Backend::cancelGitHubSignIn()
{
    if (m_loginActive)
        m_gitHub.kill();
}

void Backend::disconnectGitHub()
{
    if (githubSyncBusy())
        return;
    QLockFile lock(m_stateDirectory + "/github-sync.lock");
    lock.setStaleLockTime(0);
    if (!lock.tryLock(0) || !readGitHubState()) {
        finishGitHubSync(tr("Could not open GitHub sync settings."));
        return;
    }
    auto state = m_syncState;
    state["enabled"] = false;
    if (!saveGitHubState(state)) {
        finishGitHubSync(tr("Could not save GitHub sync settings."));
        return;
    }
    m_syncTimer.stop();
    m_syncAfterEdit.stop();
    m_syncConflict.clear();
    m_syncResolutions.clear();
    finishGitHubSync(tr("GitHub sync disconnected."));
}

void Backend::startGitHubSync(bool allowLogin)
{
    if (githubSyncBusy() || (!allowLogin && !githubSyncEnabled()))
        return;
    if (!QDir().mkpath(m_stateDirectory)) {
        finishGitHubSync(tr("Could not open the notebook folder."));
        return;
    }
    auto lock = std::make_unique<QLockFile>(m_stateDirectory + "/github-sync.lock");
    lock->setStaleLockTime(0);
    if (!lock->tryLock(0)) {
        finishGitHubSync(tr("Another Lexicon window is syncing."));
        return;
    }
    m_syncLock = std::move(lock);
    if (!readGitHubState()) {
        finishGitHubSync(tr("Could not open GitHub sync settings."));
        return;
    }
    if (!allowLogin && !githubSyncEnabled()) {
        m_syncTimer.stop();
        finishGitHubSync(tr("GitHub sync disconnected."));
        return;
    }

    m_syncStatus = tr("Connecting to GitHub…");
    emit githubSyncChanged();
    const auto openAccount = [this](bool ok, int, const QJsonObject &user) {
        const auto owner = user.value("login").toString();
        const auto account = user.value("node_id").toString();
        static const QRegularExpression username("^[a-zA-Z0-9-]+$");
        if (!ok || account.isEmpty() || !username.match(owner).hasMatch()) {
            finishGitHubSync(tr("Could not reach your GitHub account. Check GitHub CLI sign-in and try again."));
            return;
        }
        if (m_syncState.contains("account") && m_syncState.value("account").toString() != account) {
            finishGitHubSync(tr("Switch GitHub CLI back to the account this notebook was synced with."));
            return;
        }
        auto state = m_syncState;
        state["account"] = account;
        state["enabled"] = true;
        if (state != m_syncState && !saveGitHubState(state)) {
            finishGitHubSync(tr("Could not save GitHub sync settings."));
            return;
        }
        if (!m_syncTimer.isActive())
            m_syncTimer.start();
        findGitHubRepository(owner);
    };

    runGitHub({"api", "--hostname", "github.com", "user"},
              [this, allowLogin, openAccount](bool ok, int status, const QJsonObject &user) {
        if (ok || !allowLogin || (status != 401 && status != 1)) {
            openAccount(ok, status, user);
            return;
        }
        m_loginActive = true;
        m_syncStatus = tr("Waiting for GitHub sign-in…");
        emit githubSyncChanged();
        QStringList arguments{"auth", "login", "--hostname", "github.com", "--web",
                              "--git-protocol", "https", "--skip-ssh-key"};
#ifdef Q_OS_WIN
        arguments << "--clipboard";
#endif
        runGitHub(arguments,
                  [this, openAccount](bool signedIn, int, const QJsonObject &) {
            m_loginActive = false;
            m_loginCode.clear();
            m_loginUrl.clear();
            emit githubSyncChanged();
            if (signedIn)
                runGitHub({"api", "--hostname", "github.com", "user"}, openAccount);
            else
                finishGitHubSync(tr("GitHub sign-in did not complete. Try connecting again."));
        }, {}, true);
    });
}

void Backend::runGitHub(const QStringList &arguments,
                        std::function<void(bool, int, const QJsonObject &)> done,
                        const QJsonObject &input, bool login)
{
    // Every command runs to completion before the next one starts.
    m_gitHub.disconnect(this);
    const auto env = gitHubEnvironment();
    m_gitHub.setProcessEnvironment(env);

    // gh versions differ in which stream they use for sign-in instructions.
    m_gitHub.setProcessChannelMode(login ? QProcess::MergedChannels : QProcess::SeparateChannels);
    auto loginOutput = std::make_shared<QByteArray>();
    if (login) {
        connect(&m_gitHub, &QProcess::readyReadStandardOutput, this, [this, loginOutput] {
            *loginOutput += m_gitHub.readAllStandardOutput();
            auto output = QString::fromUtf8(*loginOutput);
            static const QRegularExpression colorEscape("\\x1b\\[[0-9;]*m");
            output.remove(colorEscape);
            static const QRegularExpression code(
                R"(one-time code\s*[:(]?\s*([A-Z0-9]{4}-[A-Z0-9]{4})\b)",
                QRegularExpression::CaseInsensitiveOption);
            static const QRegularExpression url(
                R"(https://github\.com/login/(?:device|oauth/authorize)(?:\?[^\s]+)?(?=\s))");
            const auto deviceCode = code.match(output).captured(1);
            auto loginUrl = url.match(output).captured();
            if (!deviceCode.isEmpty())
                loginUrl = "https://github.com/login/device";
            else if (loginUrl == "https://github.com/login/device")
                loginUrl.clear();
            if (loginUrl != m_loginUrl || deviceCode != m_loginCode) {
                m_loginUrl = loginUrl;
                m_loginCode = deviceCode;
                emit githubSyncChanged();
            }
        });
    }
    connect(&m_gitHub, &QProcess::started, this, [this, input] {
        if (!input.isEmpty())
            m_gitHub.write(QJsonDocument(input).toJson(QJsonDocument::Compact));
        m_gitHub.closeWriteChannel();
    });
    connect(&m_gitHub, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart)
            return;
#ifdef Q_OS_WIN
        finishGitHubSync(tr("Could not start GitHub sign-in. Extract the full Lexicon ZIP and try again."));
#else
        finishGitHubSync(tr("Install GitHub CLI (gh) to use GitHub sync."));
#endif
    });
    connect(&m_gitHub, &QProcess::finished, this, [this, done, loginOutput, login](int exitCode, QProcess::ExitStatus exitStatus) {
        m_gitHubTimeout.stop();
        const auto stdoutData = m_gitHub.readAllStandardOutput();
        const auto output = login ? QJsonObject{} : QJsonDocument::fromJson(stdoutData).object();
        const auto errors = QString::fromUtf8(login ? *loginOutput + stdoutData : m_gitHub.readAllStandardError());
        static const QRegularExpression httpCode("\\bHTTP (\\d{3})\\b");
        if (exitCode != 0 && (errors.contains("mise ERROR Failed to install")
                              || errors.contains("mise ERROR No version is set for shim"))) {
            finishGitHubSync(tr("GitHub CLI is unavailable. Install the github-cli package and try again."));
            return;
        }
        int status = httpCode.match(errors).captured(1).toInt();
        if (!status && (errors.contains("gh auth login")))
            status = 1;
        done(exitStatus == QProcess::NormalExit && exitCode == 0, status, output);
    });
    m_gitHubTimeout.start(login ? 15 * 60 * 1000 : 30 * 1000);
    m_gitHub.start(gitHubExecutable(env), arguments);
}

void Backend::findGitHubRepository(const QString &owner)
{
    const QString endpoint = "repos/" + owner + "/" + repositoryName;
    runGitHub({"api", "--hostname", "github.com", endpoint},
              [this, owner](bool ok, int status, const QJsonObject &repo) {
        if (ok) {
            useGitHubRepository(owner, repo);
        } else if (status == 404 && !m_syncState.contains("repository")) {
            const QJsonObject body{{"name", repositoryName}, {"private", true}, {"auto_init", true},
                                   {"description", "Lexicon notebook sync"}};
            runGitHub({"api", "--hostname", "github.com", "--method", "POST", "user/repos", "--input", "-"},
                      [this, owner](bool created, int, const QJsonObject &result) {
                if (created)
                    useGitHubRepository(owner, result);
                else
                    finishGitHubSync(tr("Could not create the private Lexicon repository. Try syncing again."));
            }, body);
        } else {
            finishGitHubSync(tr("Could not open the private Lexicon repository."));
        }
    });
}

void Backend::useGitHubRepository(const QString &owner, const QJsonObject &repo)
{
    const QString id = repo.value("node_id").toString();
    const QString fullName = owner + "/" + repositoryName;
    if (id.isEmpty() || !repo.value("private").toBool()
        || repo.value("full_name").toString().compare(fullName, Qt::CaseInsensitive) != 0
        || (m_syncState.contains("repository") && m_syncState.value("repository").toString() != id)) {
        finishGitHubSync(tr("Sync needs the original private repository %1.").arg(fullName));
        return;
    }

    auto state = m_syncState;
    state["repository"] = id;
    if (state != m_syncState && !saveGitHubState(state)) {
        finishGitHubSync(tr("Could not save GitHub sync settings."));
        return;
    }

    const QString contents = "repos/" + fullName + "/contents/";
    syncGitHubHistory(contents + "recent-lookups.json", [this, contents](const QString &error) {
        downloadGitHubNotebook(contents + "notebook.json", error);
    });
}

void Backend::downloadGitHubNotebook(const QString &endpoint, const QString &historyError)
{
    runGitHub({"api", "--hostname", "github.com", endpoint},
              [this, endpoint, historyError](bool ok, int status, const QJsonObject &file) {
        if (!ok) {
            if (status == 404 && !m_syncState.value("hasRemote").toBool())
                syncGitHubNotebook(endpoint, {}, {}, historyError);
            else
                finishGitHubSync(tr("Could not download the GitHub notebook."));
            return;
        }
        const QString sha = file.value("sha").toString();
        auto encoded = file.value("content").toString().toLatin1();
        encoded.replace("\n", "");
        const auto decoded = QByteArray::fromBase64Encoding(encoded, QByteArray::AbortOnBase64DecodingErrors);
        const auto document = QJsonDocument::fromJson(decoded.decoded);
        if (sha.isEmpty() || file.value("encoding").toString() != "base64" || !decoded
            || !document.isArray() || !validNotebook(document.array().toVariantList())
            || indexNotebook(document.array()).size() != document.array().size()) {
            finishGitHubSync(tr("The GitHub notebook is invalid or too large to sync."));
            return;
        }
        syncGitHubNotebook(endpoint, document.array(), sha, historyError);
    });
}

void Backend::syncGitHubNotebook(const QString &endpoint, const QJsonArray &remote, const QString &sha,
                                 const QString &historyError)
{
    const auto previous = indexNotebook(m_syncState.value("base").toArray());
    const auto cloud = indexNotebook(remote);
    QJsonArray merged;
    QString conflict;
    QJsonValue conflictLocal;
    QJsonValue conflictRemote;
    const bool applied = updateNotebook([&](QVariantList &entries) {
        const QJsonArray localEntries = QJsonArray::fromVariantList(entries);
        const auto local = indexNotebook(localEntries);
        if (!validNotebook(entries) || local.size() != localEntries.size())
            return false;

        // Keep local order and append words that only exist on GitHub.
        QStringList words;
        const auto wordKey = [](const QJsonValue &value) {
            return value.toObject().value("word").toString().simplified().toCaseFolded();
        };
        for (const auto &value : localEntries)
            words.append(wordKey(value));
        for (const auto &value : remote) {
            const auto word = wordKey(value);
            if (!local.contains(word))
                words.append(word);
        }
        for (const auto &word : std::as_const(words)) {
            const auto before = previous.value(word);
            const auto here = local.value(word);
            const auto there = cloud.value(word);
            auto selected = here;
            if (here == before) {
                selected = there;
            } else if (there != before && there != here) {
                const auto choice = m_syncResolutions.constFind(word);
                if (choice != m_syncResolutions.cend() && here == choice->local && there == choice->remote) {
                    selected = choice->keepLocal ? here : there;
                } else if (conflict.isEmpty()) {
                    m_syncResolutions.remove(word);
                    conflict = word;
                    conflictLocal = here;
                    conflictRemote = there;
                }
            }
            if (!selected.isUndefined())
                merged.append(selected);
        }
        if (!conflict.isEmpty())
            return false;
        entries = merged.toVariantList();
        return true;
    });
    m_syncConflict = conflict;
    m_conflictLocal = conflictLocal;
    m_conflictRemote = conflictRemote;
    if (!applied) {
        finishGitHubSync(conflict.isEmpty() ? tr("Could not update the local notebook.")
            : tr("“%1” changed on both devices. Choose which version to keep.").arg(conflict));
        return;
    }

    m_syncResolutions.clear();

    // Record what was downloaded before writing. A rejected write can retry
    // against the downloaded base without losing unsent local changes.
    auto state = m_syncState;
    state["base"] = remote;
    state["hasRemote"] = !sha.isEmpty();
    if (state != m_syncState && !saveGitHubState(state)) {
        finishGitHubSync(tr("Could not save GitHub sync settings."));
        return;
    }
    const auto synced = historyError.isEmpty() ? tr("Notebook synced with GitHub.") : historyError;
    if (!sha.isEmpty() && indexNotebook(merged) == cloud) {
        finishGitHubSync(synced);
        return;
    }
    const auto data = QJsonDocument(merged).toJson();
    if (data.size() > 1024 * 1024) {
        finishGitHubSync(tr("The notebook is too large for GitHub sync."));
        return;
    }
    QJsonObject input{{"message", "Sync Lexicon notebook"}, {"content", QString::fromLatin1(data.toBase64())}};
    if (!sha.isEmpty())
        input["sha"] = sha;
    runGitHub({"api", "--hostname", "github.com", "--method", "PUT", endpoint, "--input", "-"},
              [this, merged, synced](bool ok, int status, const QJsonObject &) {
        if (!ok) {
            finishGitHubSync(status == 409 || status == 422
                ? tr("GitHub rejected the update. Sync will check again.")
                : tr("Could not upload the notebook. Sync will retry."));
            return;
        }
        auto state = m_syncState;
        state["base"] = merged;
        state["hasRemote"] = true;
        if (saveGitHubState(state))
            finishGitHubSync(synced);
        else
            finishGitHubSync(tr("Uploaded, but could not save local sync settings."));
    }, input);
}

void Backend::syncGitHubHistory(const QString &endpoint, std::function<void(const QString &)> done)
{
    runGitHub({"api", "--hostname", "github.com", endpoint},
              [this, endpoint, done = std::move(done)](bool ok, int status, const QJsonObject &file) {
        if (!ok && status != 404) {
            done(tr("Could not download recent lookups. Sync will retry."));
            return;
        }

        const QString sha = file.value("sha").toString();
        QJsonObject remote;
        if (ok) {
            auto encoded = file.value("content").toString().toLatin1();
            encoded.replace("\n", "");
            const auto decoded = QByteArray::fromBase64Encoding(encoded, QByteArray::AbortOnBase64DecodingErrors);
            const auto document = QJsonDocument::fromJson(decoded.decoded);
            remote = document.object();
            if (sha.isEmpty() || file.value("encoding").toString() != "base64" || !decoded
                || !remote.value("lookups").isObject() || remote.value("cleared").toInteger(-1) < 0) {
                done(tr("The recent lookups file on GitHub is invalid."));
                return;
            }
            mergeHistory(remote);
        }

        const bool emptyHistory = m_history.isEmpty() && m_historyState.value("cleared").toInteger() == 0;
        if ((ok && remote == m_historyState) || (!ok && emptyHistory)) {
            done({});
            return;
        }

        const auto data = QJsonDocument(m_historyState).toJson(QJsonDocument::Compact);
        QJsonObject input{{"message", "Sync Lexicon recent lookups"}, {"content", QString::fromLatin1(data.toBase64())}};
        if (!sha.isEmpty())
            input["sha"] = sha;
        runGitHub({"api", "--hostname", "github.com", "--method", "PUT", endpoint, "--input", "-"},
                  [this, done](bool uploaded, int, const QJsonObject &) {
            done(uploaded ? QString{} : tr("Could not upload recent lookups. Sync will retry."));
        }, input);
    });
}

void Backend::finishGitHubSync(const QString &status)
{
    m_gitHubTimeout.stop();
    m_syncLock.reset();
    m_loginActive = false;
    m_loginCode.clear();
    m_loginUrl.clear();
    m_syncStatus = status;
    emit githubSyncChanged();
}
