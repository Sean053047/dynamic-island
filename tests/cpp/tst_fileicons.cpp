#include "fileicons.h"

#include <QTemporaryDir>
#include <QtTest>

class TestFileIcons : public QObject
{
    Q_OBJECT

    QTemporaryDir m_dir;
    QUrl make(const QString &name, const QByteArray &content)
    {
        QFile f(m_dir.filePath(name));
        if (f.open(QIODevice::WriteOnly))
            f.write(content);
        return QUrl::fromLocalFile(f.fileName());
    }

private Q_SLOTS:
    void byType()
    {
        QCOMPARE(FileIcons::names(make(QStringLiteral("a.pdf"), "%PDF-1.4")).first(), QStringLiteral("application-pdf"));
        // Without an extension the content tells.
        QCOMPARE(FileIcons::names(make(QStringLiteral("report"), "%PDF-1.4")).first(), QStringLiteral("application-pdf"));
        // Moved away since: the name still does.
        QCOMPARE(FileIcons::names(QUrl(QStringLiteral("file:///nowhere/b%20c.pdf"))).first(), QStringLiteral("application-pdf"));
        QVERIFY(FileIcons::names(make(QStringLiteral("a.py"), "print()")).contains(QStringLiteral("text-plain")));
    }

    void folders()
    {
        QDir(m_dir.path()).mkdir(QStringLiteral("d"));
        const QUrl url = QUrl::fromLocalFile(m_dir.filePath(QStringLiteral("d")) + QLatin1Char('/'));
        QCOMPARE(FileIcons::names(url).first(), QStringLiteral("inode-directory"));
        QVERIFY(FileIcons::names(url).contains(QStringLiteral("folder")));
        make(QStringLiteral("d/.directory"), "[Desktop Entry]\nIcon=folder-red\n");
        QCOMPARE(FileIcons::names(url).first(), QStringLiteral("folder-red"));
        make(QStringLiteral("d/.directory"), "[Desktop Entry]\nIcon=./own.png\n");
        QCOMPARE(FileIcons::names(url).first(), m_dir.filePath(QStringLiteral("d/own.png")));
        QCOMPARE(FileIcons::names(QUrl::fromLocalFile(QDir::homePath())).first(), QStringLiteral("user-home"));
    }

    void shortcuts()
    {
        QCOMPARE(FileIcons::names(make(QStringLiteral("x.desktop"), "[Desktop Entry]\nType=Application\nIcon=firefox\n")).first(), QStringLiteral("firefox"));
    }
};

QTEST_GUILESS_MAIN(TestFileIcons)
#include "tst_fileicons.moc"
