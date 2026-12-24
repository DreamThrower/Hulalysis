// app.h — "hula" sa QML. Hawak nito ang listahan ng coin (hanggang 10), ang iisang
// WebSocket para sa lahat, at ang listahan ng USDT pairs para sa coin picker.
#pragma once

#include "engine.h"

#include <QNetworkAccessManager>
#include <QObject>
#include <QTimer>
#include <QVariantList>
#include <QWebSocket>

class HulaApp : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QList<QObject *> coins READ coins NOTIFY coinsChanged)
    Q_PROPERTY(QStringList symbols READ symbols NOTIFY coinsChanged)
    Q_PROPERTY(int maxCoins READ maxCoins CONSTANT)
    Q_PROPERTY(bool live READ live NOTIFY liveChanged)
    Q_PROPERTY(QVariantList markets READ markets NOTIFY marketsChanged)
    Q_PROPERTY(bool marketsBusy READ marketsBusy NOTIFY marketsChanged)
    Q_PROPERTY(QString marketsError READ marketsError NOTIFY marketsChanged)

public:
    explicit HulaApp(QObject *parent = nullptr);

    static constexpr int MaxCoins = 10;

    QList<QObject *> coins() const;
    QStringList symbols() const { return m_symbols; }
    int maxCoins() const { return MaxCoins; }
    bool live() const { return m_live; }
    QVariantList markets() const { return m_markets; }
    bool marketsBusy() const { return m_marketsBusy; }
    QString marketsError() const { return m_marketsError; }

    Q_INVOKABLE void setSymbols(const QStringList &list);   // galing sa picker, nasa tamang ayos na
    Q_INVOKABLE void loadMarkets();                         // lahat ng USDT pair + presyo
    Q_INVOKABLE void refreshAll();

signals:
    void coinsChanged();
    void liveChanged();
    void marketsChanged();

private:
    void connectSocket();
    void onSocketMessage(const QString &msg);
    void sendTopics(const QString &op, const QStringList &symbols);
    void setLive(bool on);
    void save() const;

    QString m_restBase;
    QString m_wsUrl;
    QNetworkAccessManager m_net;

    QStringList m_symbols;                       // ayos na nakikita sa screen
    QHash<QString, CoinEngine *> m_engines;      // symbol -> engine

    QWebSocket *m_ws = nullptr;                  // bago bawat reconnect
    bool m_live = false;
    QTimer m_pingTimer;
    QTimer m_reconnectTimer;
    QTimer m_priceTimer;
    QTimer m_recomputeTimer;
    QTimer m_refreshTimer;

    QVariantList m_markets;
    bool m_marketsBusy = false;
    QString m_marketsError;
};
