// sessions.cpp
#include "sessions.h"

#include <QTimeZone>
#include <QVector>
#include <algorithm>

namespace {

// Huling Linggo ng isang buwan
QDate lastSunday(int year, int month)
{
    QDate d(year, month, QDate(year, month, 1).daysInMonth());
    while (d.dayOfWeek() != Qt::Sunday) d = d.addDays(-1);
    return d;
}

// Ika-n na Linggo ng isang buwan (n = 1, 2, ...)
QDate nthSunday(int year, int month, int n)
{
    QDate d(year, month, 1);
    while (d.dayOfWeek() != Qt::Sunday) d = d.addDays(1);
    return d.addDays(7 * (n - 1));
}

// EU DST: huling Linggo ng Marso 01:00 UTC hanggang huling Linggo ng Oktubre 01:00 UTC
bool londonDst(const QDateTime &utc)
{
    const int y = utc.date().year();
    const QDateTime start(lastSunday(y, 3), QTime(1, 0), QTimeZone::utc());
    const QDateTime end(lastSunday(y, 10), QTime(1, 0), QTimeZone::utc());
    return utc >= start && utc < end;
}

// US DST: ika-2 Linggo ng Marso 07:00 UTC hanggang unang Linggo ng Nobyembre 06:00 UTC
bool newYorkDst(const QDateTime &utc)
{
    const int y = utc.date().year();
    const QDateTime start(nthSunday(y, 3, 2), QTime(7, 0), QTimeZone::utc());
    const QDateTime end(nthSunday(y, 11, 1), QTime(6, 0), QTimeZone::utc());
    return utc >= start && utc < end;
}

QVector<Session> opensForDay(const QDate &day)
{
    QVector<Session> out;
    // Tokyo 09:00-18:00 JST = 00:00-09:00 UTC
    {
        const QDateTime o(day, QTime(0, 0), QTimeZone::utc());
        out.append({"Asia (Tokyo)", "Asia", o, o.addSecs(9 * 3600)});
    }
    // London 08:00-17:00 lokal
    {
        QDateTime o(day, QTime(8, 0), QTimeZone::utc());
        if (londonDst(o)) o = o.addSecs(-3600);
        out.append({"London", "London", o, o.addSecs(9 * 3600)});
    }
    // New York 08:00-17:00 lokal
    {
        QDateTime o(day, QTime(13, 0), QTimeZone::utc());
        if (newYorkDst(o)) o = o.addSecs(-3600);
        out.append({"New York", "NY", o, o.addSecs(9 * 3600)});
    }
    return out;
}

} // namespace

namespace sessions {

SessionInfo at(const QDateTime &nowUtc)
{
    QVector<Session> all;
    for (int d = -2; d <= 1; ++d) all += opensForDay(nowUtc.date().addDays(d));
    std::sort(all.begin(), all.end(), [](const Session &a, const Session &b) { return a.open < b.open; });

    SessionInfo info;
    for (int i = 0; i < all.size(); ++i) {
        if (all[i].open <= nowUtc) {
            info.current = all[i];
            info.previous = i > 0 ? all[i - 1] : Session{};
        } else {
            info.next = all[i];
            break;
        }
    }
    return info;
}

} // namespace sessions
