// indicators.cpp — parehong formula ng chart_checker.py
#include "indicators.h"

#include <algorithm>
#include <cmath>

namespace ind {

double ema(const QVector<double> &values, int period)
{
    if (values.size() < period) return values.isEmpty() ? 0 : values.last();
    const double k = 2.0 / (period + 1);
    double result = 0;
    for (int i = 0; i < period; ++i) result += values[i];
    result /= period;                                   // simulan sa simple average
    for (int i = period; i < values.size(); ++i)
        result = values[i] * k + result * (1 - k);
    return result;
}

double sma(const QVector<double> &values, int period)
{
    if (values.size() < period) return 0;
    double sum = 0;
    for (int i = values.size() - period; i < values.size(); ++i) sum += values[i];
    return sum / period;
}

double rsi(const QVector<double> &closes, int period)
{
    if (closes.size() <= period) return 50;
    QVector<double> gains, losses;
    gains.reserve(closes.size());
    losses.reserve(closes.size());
    for (int i = 1; i < closes.size(); ++i) {
        const double change = closes[i] - closes[i - 1];
        gains.append(std::max(change, 0.0));
        losses.append(std::max(-change, 0.0));
    }
    double avgGain = 0, avgLoss = 0;
    for (int i = 0; i < period; ++i) { avgGain += gains[i]; avgLoss += losses[i]; }
    avgGain /= period;
    avgLoss /= period;
    for (int i = period; i < gains.size(); ++i) {           // Wilder's method
        avgGain = (avgGain * (period - 1) + gains[i]) / period;
        avgLoss = (avgLoss * (period - 1) + losses[i]) / period;
    }
    if (avgLoss == 0) return 100;
    return 100 - 100 / (1 + avgGain / avgLoss);
}

void swingPoints(const QVector<Candle> &c, int side, QVector<double> &highs, QVector<double> &lows)
{
    highs.clear();
    lows.clear();
    for (int i = side; i < c.size() - side; ++i) {
        bool isHigh = true, isLow = true;
        for (int j = i - side; j <= i + side; ++j) {
            if (j == i) continue;
            if (!(c[i].high > c[j].high)) isHigh = false;
            if (!(c[i].low < c[j].low)) isLow = false;
        }
        if (isHigh) highs.append(c[i].high);
        if (isLow) lows.append(c[i].low);
    }
}

QString bsColor(double r)
{
    if (r > 1.2) return QStringLiteral("green");
    if (r < 0.8) return QStringLiteral("red");
    return QStringLiteral("amber");
}

TimeframeResult analyze(const QVector<Candle> &closed)
{
    TimeframeResult r;
    QVector<double> closes;
    closes.reserve(closed.size());
    for (const Candle &k : closed) closes.append(k.close);
    if (closes.isEmpty()) { r.verdict = "amber"; r.structureLabel = "—"; return r; }

    const double price = closes.last();
    const double eFast = ema(closes, EmaFast);
    const double eSlow = ema(closes, EmaSlow);
    r.ema50 = eSlow;
    r.rsi = rsi(closes);

    // 1. Structure: huling 2 swing high at huling 2 swing low
    QVector<double> highs, lows;
    swingPoints(closed, SwingSide, highs, lows);
    if (!highs.isEmpty()) r.lastSwingHigh = highs.last();
    if (!lows.isEmpty()) r.lastSwingLow = lows.last();
    if (highs.size() < 2 || lows.size() < 2) {
        r.structureScore = 0; r.structureLabel = "—";
    } else {
        const bool hh = highs.last() > highs[highs.size() - 2];
        const bool hl = lows.last() > lows[lows.size() - 2];
        if (hh && hl)        { r.structureScore = 1;  r.structureLabel = "HH/HL"; }
        else if (!hh && !hl) { r.structureScore = -1; r.structureLabel = "LH/LL"; }
        else                 { r.structureScore = 0;  r.structureLabel = "Mixed"; }
    }
    r.checks.append({r.structureScore, "Structure " + r.structureLabel});

    // 2. Presyo vs EMA50
    r.priceAboveEma50 = price > eSlow;
    r.checks.append({r.priceAboveEma50 ? 1 : -1, r.priceAboveEma50 ? "Above EMA50" : "Below EMA50"});

    // 3. EMA20 vs EMA50
    r.emaUp = eFast > eSlow;
    r.checks.append({r.emaUp ? 1 : -1, r.emaUp ? "EMA20 up" : "EMA20 down"});

    // 4. RSI (45-55 neutral)
    r.checks.append({r.rsi > 55 ? 1 : (r.rsi < 45 ? -1 : 0), QString("RSI %1").arg(r.rsi, 0, 'f', 1)});

    for (const Check &c : r.checks) r.score += c.score;
    r.verdict = r.score >= 2 ? "green" : (r.score <= -2 ? "red" : "amber");
    return r;
}

} // namespace ind
