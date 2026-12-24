// sessions.h — mga trading session (Asia, London, New York) batay sa UTC, may DST
#pragma once

#include <QDateTime>
#include <QString>

struct Session {
    QString name;        // "Asia (Tokyo)" | "London" | "New York"
    QString shortName;   // "Asia" | "London" | "NY"
    QDateTime open;      // UTC
    QDateTime close;     // UTC
    bool isValid() const { return open.isValid(); }
};

struct SessionInfo {
    Session current;     // pinakabagong nagbukas (kahit sarado na)
    Session previous;    // ang nagbukas bago ang current
    Session next;        // susunod na magbubukas
};

namespace sessions {
// Lahat ng oras ay UTC. Tokyo: walang DST. London at New York: may DST.
SessionInfo at(const QDateTime &nowUtc);
}
