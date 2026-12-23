#include "fileicons.h"

#include <KConfig>
#include <KConfigGroup>
#include <QDir>
#include <QFileInfo>
#include <QIcon>
#include <QMimeDatabase>
#include <QStandardPaths>

namespace
{
// Icon= of a .desktop or .directory file: a name, or a picture's path (./ is beside the file).
QString chosenIcon(const QString &file)
{
    const KConfig config(file, KConfig::SimpleConfig);
    const QString icon = config.group(QStringLiteral("Desktop Entry")).readEntry("Icon", QString());
    return icon.startsWith(QLatin1String("./")) ? QFileInfo(file).absoluteDir().absoluteFilePath(icon.mid(2)) : icon;
}

QString placeIcon(const QString &path)
{
    static const std::pair<QStandardPaths::StandardLocation, const char *> places[] = {
        {QStandardPaths::HomeLocation, "user-home"},
        {QStandardPaths::DesktopLocation, "user-desktop"},
        {QStandardPaths::DownloadLocation, "folder-download"},
        {QStandardPaths::DocumentsLocation, "folder-documents"},
        {QStandardPaths::PicturesLocation, "folder-pictures"},
        {QStandardPaths::MusicLocation, "folder-music"},
        {QStandardPaths::MoviesLocation, "folder-videos"},
    };
    // Home first: a place that isn't set up is reported as home itself.
    for (const auto &[place, icon] : places)
        if (QDir::cleanPath(QStandardPaths::writableLocation(place)) == path)
            return QString::fromLatin1(icon);
    return {};
}
}

QStringList FileIcons::names(const QUrl &url)
{
    QStringList out;
    const QMimeDatabase db;
    QMimeType type;
    if (url.isLocalFile()) {
        const QString path = QDir::cleanPath(url.toLocalFile());
        const QFileInfo info(path);
        if (info.isDir()) {
            const QString own = path + QStringLiteral("/.directory");
            if (QFileInfo::exists(own))
                out << chosenIcon(own);
            out << placeIcon(path);
        } else if (info.isFile() && path.endsWith(QLatin1String(".desktop"))) {
            out << chosenIcon(path);
        }
        // Looks inside when the name doesn't tell; by name alone when the file is gone.
        type = db.mimeTypeForFile(info);
    } else {
        type = db.mimeTypeForUrl(url);
    }
    out << type.iconName() << type.genericIconName();
    // A more general type's icon, as Dolphin does: a script shows as text in a theme without its own.
    for (const QString &parent : type.allAncestors())
        out << db.mimeTypeForName(parent).iconName();
    out << QStringLiteral("unknown");
    out.removeAll(QString());
    out.removeDuplicates();
    return out;
}

QString FileIcons::icon(const QUrl &url) const
{
    const QStringList all = names(url);
    for (const QString &name : all)
        if (name.startsWith(QLatin1Char('/')) ? QFileInfo::exists(name) : QIcon::hasThemeIcon(name))
            return name;
    return all.last();
}
