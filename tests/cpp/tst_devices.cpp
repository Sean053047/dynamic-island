#include "logitechreceiver.h"
#include "podslink.h"

#include <QSignalSpy>
#include <QTest>

#include <fcntl.h>
#include <sys/socket.h>
#include <unistd.h>

using State = PodsLink::State;
static QByteArray hex(const char *s) { return QByteArray::fromHex(s); }

class TestDevices : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    // Both in the ears, the case shut away: as AirPods 4 sent it.
    void podsInBothEars()
    {
        State s;
        QVERIFY(PodsLink::toMap(s).isEmpty());
        QVERIFY(PodsLink::take(hex("04000400040003 0401560201 0201540201 0801000401"), s));
        QVERIFY(PodsLink::take(hex("0400040006000000"), s));
        QCOMPARE(s.left, (PodsLink::Part{86, false, true}));
        QCOMPARE(s.right, (PodsLink::Part{84, false, true}));
        QVERIFY(!s.box.live);
        QCOMPARE(s.box.level, -1);
        QCOMPARE(s.leftAt, "ear");
        QCOMPARE(s.rightAt, "ear");
    }
    // The ear report's first one is the side the battery report starts with.
    void podsSides()
    {
        State s;
        PodsLink::take(hex("04000400040003 0201540201 0401560201 0801400201"), s);
        PodsLink::take(hex("0400040006000001"), s);
        QCOMPARE(s.rightAt, "ear");
        QCOMPARE(s.leftAt, "out");
        // One in the case charges there, whichever came first.
        PodsLink::take(hex("04000400040003 0201540101 0401560201 0801400201"), s);
        PodsLink::take(hex("0400040006000002"), s);
        QCOMPARE(s.rightAt, "case");
        QCOMPARE(s.leftAt, "ear");
        // The case closes: its level stays, as an old one.
        PodsLink::take(hex("04000400040003 0201540101 0401560201 0801000401"), s);
        QCOMPARE(s.box, (PodsLink::Part{64, false, false}));
        // Then the one inside can't be reached either; it's still in there, until it's out again.
        PodsLink::take(hex("0400040006000003"), s);
        PodsLink::take(hex("04000400040003 0401560201 0201000401 0801000401"), s);
        QCOMPARE(s.leftAt, "ear");
        QCOMPARE(s.rightAt, "case");
        PodsLink::take(hex("0400040006000001"), s);
        QCOMPARE(s.rightAt, "out");
    }
    // As recorded from AirPods 4: the right one in the open case.
    void podsRecorded()
    {
        State s;
        PodsLink::take(hex("04000400040003 0401460201 02014f0101 0801500201"), s);
        PodsLink::take(hex("0400040006000002"), s);
        QCOMPARE(s.leftAt, "ear");
        QCOMPARE(s.rightAt, "case");
        QCOMPARE(s.box, (PodsLink::Part{80, false, true}));
    }
    // As recorded: the left one out, into the case and back in the ear, then the same with the right one.
    // The sides must never be swapped, not even until the next battery report.
    void podsLeadChanges()
    {
        State s;
        PodsLink::take(hex("04000400 04 00 03 04 01 41 02 01 02 01 4d 02 01 08 01 00 04 01"), s);
        PodsLink::take(hex("04000400 06 00 00 00"), s);
        const struct { const char *packet, *places; } steps[] = {
            {"04000400 06 00 01 00", "out ear"},
            {"04000400 06 00 00 01", "out ear"},
            {"04000400 04 00 03 02 01 4d 02 01 04 01 41 02 01 08 01 00 04 01", "out ear"},
            {"04000400 06 00 00 01", "out ear"},
            {"04000400 06 00 00 02", "case ear"},
            {"04000400 04 00 03 02 01 4d 02 01 04 01 41 01 01 08 01 4e 02 01", "case ear"},
            {"04000400 06 00 00 01", "out ear"},
            {"04000400 04 00 03 02 01 4d 02 01 04 01 41 02 01 08 01 00 04 01", "out ear"},
            {"04000400 06 00 00 00", "ear ear"},
            {"04000400 06 00 01 00", "ear out"},
            {"04000400 06 00 00 01", "ear out"},
            {"04000400 04 00 03 04 01 41 02 01 02 01 4d 02 01 08 01 00 04 01", "ear out"},
            {"04000400 06 00 00 02", "ear case"},
            {"04000400 04 00 03 04 01 41 02 01 02 01 4d 01 01 08 01 ff 04 01", "ear case"},
            {"04000400 06 00 00 01", "ear out"},
            {"04000400 06 00 00 00", "ear ear"},
        };
        int n = 0;
        for (const auto &step : steps) {
            QVERIFY(PodsLink::take(hex(step.packet), s));
            QVERIFY2(s.leftAt + ' ' + s.rightAt == QLatin1String(step.places), qPrintable(QStringLiteral("step %1: %2 %3").arg(n).arg(s.leftAt, s.rightAt)));
            ++n;
        }
        // Its level from when it last answered.
        QCOMPARE(s.box, (PodsLink::Part{78, false, false}));
    }
    void podsDamagedPackets()
    {
        State s;
        const State before = s;
        for (const char *p : {"", "0400", "040004000400", "04000400040003", "040004000400030401560201", "0400040006", "04000400060000", "040004000900"})
            QVERIFY(!PodsLink::take(hex(p), s));
        QCOMPARE(s, before);
    }

    void boltReceiverPart()
    {
        const QByteArray bolt = "DRIVER=hid-generic\nHID_ID=0003:0000046D:0000C548\nHID_NAME=Logitech USB Receiver\n";
        QVERIFY(LogitechReceiver::isReceiver(bolt, hex("0600ff0901a101")));
        // Its keyboard part, and another maker's.
        QVERIFY(!LogitechReceiver::isReceiver(bolt, hex("05010906a101")));
        QVERIFY(!LogitechReceiver::isReceiver("HID_ID=0003:00003297:00001977\n", hex("0600ff0901a101")));
    }

    // A made-up receiver at the other end of a socket pair.
    void boltMouse()
    {
        int fd[2];
        QCOMPARE(::socketpair(AF_UNIX, SOCK_SEQPACKET | SOCK_NONBLOCK, 0, fd), 0);
        const auto got = [&] {
            char b[64];
            const ssize_t n = ::read(fd[1], b, sizeof b);
            return n > 0 ? QByteArray(b, n).toHex() : QByteArray();
        };
        const auto say = [&](const char *m) {
            const QByteArray b = hex(m).leftJustified(hex(m).startsWith('\x10') ? 7 : 20, 0);
            QCOMPARE(::write(fd[1], b.constData(), size_t(b.size())), b.size());
            QTest::qWait(20);
        };
        LogitechReceiver r;
        r.attach(fd[0]);
        QCOMPARE(got(), "10ff8000000100");
        QCOMPARE(got(), "10ff8002020000");
        // A mouse in slot 2 is on: its name and battery are asked for.
        say("1002411002 34b0");
        QCOMPARE(got(), "10ff83b5620100");
        QCOMPARE(got(), "1002000a100400");
        QCOMPARE(r.devices().size(), 1);
        QCOMPARE(r.devices().at(0).toMap().value("name").toString(), "Logitech mouse");
        QCOMPARE(r.devices().at(0).toMap().value("battery").toInt(), -1);
        say("11ff83b5 62 01 09 4d58204d6173746572");
        say("1102000a 08");
        QCOMPARE(got(), "1002081a000000");
        say("1102081a 37 04 00");
        QVariantMap d = r.devices().at(0).toMap();
        QCOMPARE(d.value("name").toString(), "MX Master");
        QCOMPARE(d.value("kind").toString(), "mouse");
        QCOMPARE(d.value("battery").toInt(), 55);
        QCOMPARE(got(), "1002000c220100");
        QCOMPARE(got(), "1002000d1b0400");
        QVERIFY(!d.value("charging").toBool());
        // It says by itself that it's charging.
        say("11020800 38 04 01");
        d = r.devices().at(0).toMap();
        QCOMPARE(d.value("battery").toInt(), 56);
        QVERIFY(d.value("charging").toBool());
        // Another program's answer changes nothing.
        say("1102081b 01 01 00");
        QCOMPARE(r.devices().at(0).toMap().value("battery").toInt(), 56);
        r.refresh();
        QCOMPARE(got(), "1002081a000000");
        // Switched off, then on again.
        say("1002411042 34b0");
        QVERIFY(r.devices().isEmpty());
        say("1002411002 34b0");
        QCOMPARE(r.devices().at(0).toMap().value("battery").toInt(), 56);
        // The receiver is unplugged.
        ::close(fd[1]);
        QTRY_VERIFY(r.devices().isEmpty());
    }
    // Speed and buttons of a mouse, as recorded from an M750 (with fewer buttons).
    void boltMouseSettings()
    {
        int fd[2];
        QCOMPARE(::socketpair(AF_UNIX, SOCK_SEQPACKET | SOCK_NONBLOCK, 0, fd), 0);
        const auto got = [&] {
            char b[64];
            const ssize_t n = ::read(fd[1], b, sizeof b);
            return n > 0 ? QByteArray(b, n).toHex() : QByteArray();
        };
        const auto say = [&](const char *m) {
            const QByteArray b = hex(m).leftJustified(hex(m).startsWith('\x10') ? 7 : 20, 0);
            QCOMPARE(::write(fd[1], b.constData(), size_t(b.size())), b.size());
            QTest::qWait(20);
        };
        LogitechReceiver r;
        r.setProperty("saved", QVariantMap{{"b02c", QVariantMap{{"dpi", 1200}, {"button:83", 86}}}});
        r.attach(fd[0]);
        say("1002410002 2cb0");
        say("1102000a 08");
        say("1102081a 4b 08 00");
        while (!got().isEmpty()) { }
        say("1102000c 0e");
        QCOMPARE(got(), "10020e1c000000");
        say("11020e1c 00 0190 e064 0fa0");
        QCOMPARE(got(), "10020e2c000000");
        // The saved speed goes back on it.
        say("11020e2c 00 03e8 03e8");
        QCOMPARE(got(), "11020e3c0004b0" + QByteArray(26, '0'));
        say("11020e3c 00 04b0");
        QCOMPARE(got(), "10020e2c000000");
        say("11020e2c 00 04b0 03e8");
        QVariantMap d = r.devices().at(0).toMap();
        QCOMPARE(d.value("dpi").toInt(), 1200);
        QCOMPARE(d.value("dpis").toList().size(), 37);
        QCOMPARE(d.value("dpis").toList().last().toInt(), 4000);
        // Three buttons: left, back, forward. Back does forward's work, as saved.
        say("1102000d 09");
        QCOMPARE(got(), "1002090d000000");
        say("1102090d 03");
        QCOMPARE(got(), "1002091d000000");
        say("1102091d 0050 0038 01 00 01 00 04");
        QCOMPARE(got(), "1002091d010000");
        say("1102091d 0053 003c 31 00 02 03 0d");
        QCOMPARE(got(), "1002091d020000");
        say("1102091d 0056 003e 31 00 02 03 0d");
        QCOMPARE(got(), "1002092d005000");
        say("1102092d 0050 00 0050");
        QCOMPARE(got(), "1002092d005300");
        say("1102092d 0053 00 0053");
        QCOMPARE(got(), "1102093d0053000056" + QByteArray(22, '0'));
        QCOMPARE(got(), "1002092d005600");
        say("1102092d 0056 00 0056");
        const QVariantList buttons = r.devices().at(0).toMap().value("buttons").toList();
        QCOMPARE(buttons.size(), 2);
        QCOMPARE(buttons.at(0).toMap().value("to").toInt(), 86);
        QCOMPARE(buttons.at(0).toMap().value("choices").toList(), (QVariantList{80, 83, 86}));
        // Only what it can do is sent.
        r.set("bolt:b02c:2", "dpi", 1234);
        r.set("bolt:b02c:2", "button:83", 253);
        r.set("bolt:b02c:3", "dpi", 800);
        QCOMPARE(got(), "");
        r.set("bolt:b02c:2", "dpi", 800);
        QCOMPARE(got(), "11020e3c000320" + QByteArray(26, '0'));
        ::close(fd[1]);
    }
    void podsSettings()
    {
        QMap<QString, QByteArray> s;
        QVERIFY(PodsLink::takeSetting(hex("0400040009000d01000000"), s));
        QVERIFY(PodsLink::takeSetting(hex("0400040009001f50500000"), s));
        // Not one that's shown here, and one cut short.
        QVERIFY(!PodsLink::takeSetting(hex("0400040009003e02000000"), s));
        QVERIFY(!PodsLink::takeSetting(hex("0400040009000d0100"), s));
        QCOMPARE(PodsLink::settingPacket("noise", 4, s), hex("0400040009000d04000000"));
        QCOMPARE(PodsLink::settingPacket("tone", 30, s), hex("0400040009001f1e500000"));
        QCOMPARE(PodsLink::settingPacket("noise", 5, s), QByteArray());
        // They never said they have it.
        QCOMPARE(PodsLink::settingPacket("talk", 1, s), QByteArray());
    }
    void boltOlderBattery()
    {
        int fd[2];
        QCOMPARE(::socketpair(AF_UNIX, SOCK_SEQPACKET | SOCK_NONBLOCK, 0, fd), 0);
        LogitechReceiver r;
        r.attach(fd[0]);
        for (const char *m : {"10014110010110", "1101000a00000000000000000000000000000000", "1101000a06000000000000000000000000000000", "1101060a32140000000000000000000000000000"}) {
            const QByteArray b = hex(m);
            QCOMPARE(::write(fd[1], b.constData(), size_t(b.size())), b.size());
            QTest::qWait(20);
        }
        const QVariantMap d = r.devices().at(0).toMap();
        QCOMPARE(d.value("kind").toString(), "keyboard");
        QCOMPARE(d.value("battery").toInt(), 50);
        ::close(fd[1]);
    }
};

QTEST_GUILESS_MAIN(TestDevices)
#include "tst_devices.moc"
