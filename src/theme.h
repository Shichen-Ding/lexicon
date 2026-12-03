#pragma once

#include <QColor>
#include <QFileSystemWatcher>
#include <QObject>
#include <QProcess>
#include <QTimer>

// Follows the Omarchy accent and Hyprland's window rounding live, so the app
// looks like the rest of the desktop and keeps looking that way after a theme
// switch. Constructed with a directory and a fake hyprctl in tests.
class Theme : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString accentOverride READ accentOverride WRITE setAccentOverride NOTIFY changed)
    Q_PROPERTY(QString accent READ accent NOTIFY changed)
    Q_PROPERTY(QString accentForeground READ accentForeground NOTIFY changed)
    Q_PROPERTY(int radius READ radius NOTIFY changed)

public:
    explicit Theme(const QString &currentDirectory = {}, QObject *parent = nullptr,
                   const QString &hyprctl = {});
    ~Theme() override;

    QString accent() const { return m_accentOverride.isEmpty() ? m_accent : m_accentOverride; }
    QString accentOverride() const { return m_accentOverride; }
    void setAccentOverride(const QString &color);
    QString accentForeground() const;
    Q_INVOKABLE QColor tintedGray(const QColor &base, const QColor &accent) const;
    int radius() const { return m_radius; }

    static QString readAccent(const QString &path);

signals:
    void changed();

private:
    void reload();
    void refreshRounding();

    QString m_directory;
    QString m_accent = "#FFD60A";
    QString m_accentOverride;
    QFileSystemWatcher m_watcher;
    QTimer m_debounce;
    QString m_hyprctl;
    int m_radius = 0;
    QProcess m_roundingProcess;
    QTimer m_roundingPoll, m_roundingTimeout;
};
