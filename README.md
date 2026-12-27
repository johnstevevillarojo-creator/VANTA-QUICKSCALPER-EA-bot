# VANTA QUICKSCALPER EA

## Current build
- Source: `Experts/VANTA_QUICKSCALPER.mq5`
- Version: 2.00
- **Demo-only:** initialization is rejected on a real-money MT5 account.
- Strategy: M1 breakout using two pending orders around the previous fully closed candle: BUY STOP above its high and SELL STOP below its low, each with a configurable point buffer.
- Entry control: maximum one open position for this EA on the attached symbol. When either pending order triggers, the EA cancels its opposite pending order.
- Pending orders: expire after the configured number of M1 bars (default 3). The EA waits for outstanding pending orders to expire before placing another pair.
- Initial protection: stop loss is a gold price distance (default 3.0 price units); no fixed take-profit is used.
- Trailing: once reported floating profit plus swap reaches 2.00 account-currency units, the EA starts trailing the stop at a distance intended to represent 1.00 account-currency unit for the current position volume. The stop only moves in the protective direction.
- Daily protection: locks trading for the broker-server calendar day after account equity falls by the configured amount (default 10.00 account-currency units). This is account-wide and can be affected by other trades on the account.
- Spread filter: new pending pairs are not placed when spread exceeds the configured points limit.

## Important limitations and testing
- The activation and trailing calculations use MT5's reported position profit + swap and the symbol's tick-value metadata. Commission/fees, currency conversion, tick-value changes, spread, slippage, gaps, and broker stop/freeze levels can make the realized result differ from the nominal $2/$1 settings.
- The $3 initial stop is a price distance, not a fixed account-currency loss. Actual risk depends on lot size and the broker's gold contract specifications.
- Pending order expiry and stop-distance rules are broker-dependent. Confirm the exact gold symbol (for example XAUUSD, XAUUSDm, or GOLD) and contract specifications.
- This source has been committed to GitHub, but it has **not** been compiled in MetaEditor or validated in MT5 Strategy Tester. Do not run it live.

## Install on MT5 (Windows terminal or Windows VPS)
1. Download `Experts/VANTA_QUICKSCALPER.mq5` from this repository.
2. In MT5 choose **File -> Open Data Folder**.
3. Open `MQL5/Experts` and copy the file there.
4. Open MetaEditor, open the file, and press **F7**. Resolve any compiler errors before proceeding.
5. In MT5 log in to a **demo** account, open the broker's exact gold symbol on M1, and attach VANTA QUICKSCALPER.
6. Enable Algo Trading only on the demo terminal. Check Experts and Journal for order placement, cancellation, trailing modifications, and errors.
7. Run Strategy Tester first, then forward-test on demo. Verify both pending orders, one-position behavior, opposite-order cancellation, expiry, initial SL, trailing activation, and daily lock.

## Default inputs
| Input | Default |
|---|---:|
| LotSize | 0.01 |
| EntryBufferPoints | 30 |
| PendingExpiryBars | 3 |
| StopLossDistance | 3.0 gold price units |
| TrailActivationMoney | 2.00 account-currency units |
| TrailDistanceMoney | 1.00 account-currency unit |
| MaxDailyLossMoney | 10.00 account-currency units |
| MaxSpreadPoints | 100 |
| SlippagePoints | 30 |

This is experimental demo software, not a guarantee of profitability. Compilation, Strategy Tester validation, and sustained demo forward-testing are required before any further decision.
