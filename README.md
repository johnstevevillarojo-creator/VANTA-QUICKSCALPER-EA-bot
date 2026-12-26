# VANTA QUICKSCALPER EA

## Current build
- Source: `Experts/VANTA_QUICKSCALPER.mq5`
- Version: 1.20
- **Demo-only:** initialization is rejected on a real-money MT5 account.
- Strategy: M5 EMA 20/50 trend + closed-candle pullback + RSI(14) confirmation.
- Basket: up to 4 entries, one new entry per signal candle, same direction only.
- Basket target: closes this EA's positions on the attached symbol when floating profit + swap reaches the configured account-currency target.
- Daily protection: locks new entries for the broker-server calendar day after account equity falls by the configured amount. This is account-wide and can be affected by other trades on the account.
- Per-position SL/TP: configured as gold price distances, not points.

## Important limitations
- The basket target uses the open positions' reported profit and swap. Broker commissions/fees may mean the final realized net result differs from the target.
- A $2 target and $10 daily loss limit are examples/default inputs, not guarantees of profitability or maximum possible loss. Slippage, gaps, spread, and execution conditions can change results.
- Four simultaneous positions require an MT5 hedging account.
- The EA trades the chart symbol. Attach it to the broker's exact gold symbol (for example XAUUSD, XAUUSDm, or GOLD) after confirming the contract specifications.
- This source has been committed to GitHub, but it has **not** been compiled in MetaEditor or validated in MT5 Strategy Tester yet.

## Install on MT5 (Windows terminal or Windows VPS)
1. Download `Experts/VANTA_QUICKSCALPER.mq5` from this repository.
2. In MT5 choose **File -> Open Data Folder**.
3. Open `MQL5/Experts` and copy the file there.
4. Open MetaEditor, open the file, and press **F7**. Resolve any compiler errors before proceeding.
5. In MT5 open a **demo** account, open the broker's gold chart, choose M5, and attach VANTA QUICKSCALPER.
6. Enable Algo Trading only on the demo terminal. Check the Experts and Journal tabs for initialization and execution messages.
7. First run Strategy Tester with the broker's available XAUUSD history. Then forward-test on demo and inspect every order, stop, spread, and close.

## Default inputs
| Input | Default |
|---|---:|
| LotSize | 0.01 |
| MaxEntries | 4 |
| SignalTimeframe | M5 |
| FastEMA / SlowEMA | 20 / 50 |
| RSI | 14 |
| StopLossDistance | 3.0 price units |
| TakeProfitDistance | 4.0 price units |
| ProfitTargetMoney | 2.0 account-currency units |
| MaxDailyLossMoney | 10.0 account-currency units |
| MaxSpreadPoints | 100 |

Do not use on a live account. The EA is experimental and requires compilation, Strategy Tester validation, and sustained demo forward-testing before any further decision.
