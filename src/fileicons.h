#pragma once

#include <QObject>
#include <QStringList>
#include <QUrl>
#include <qqmlintegration.h>

// The icon the file manager shows for a file, by its name in the icon theme.
class FileIcons : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

public:
    using QObject::QObject;

    // The first of names() that the icon theme has.
    Q_INVOKABLE QString icon(const QUrl &url) const;
    // Best first: the icon chosen for a folder or shortcut, then the one for the type of file.
    static QStringList names(const QUrl &url);
};
