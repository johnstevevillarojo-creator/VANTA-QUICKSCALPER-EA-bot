//+------------------------------------------------------------------+
//| VANTA QUICKSCALPER V1.20                                         |
//| DEMO ONLY | XAUUSD / broker gold symbol | EMA pullback            |
//+------------------------------------------------------------------+
#property strict
#property version   "1.20"
#property description "VANTA QUICKSCALPER - demo-only EMA pullback EA"

#include <Trade/Trade.mqh>
CTrade trade;

//--- Execution and basket settings
input double LotSize              = 0.01;
input int    MaxEntries            = 4;
input ulong  MagicNumber           = 27122026;

//--- Signal settings
input ENUM_TIMEFRAMES SignalTimeframe = PERIOD_M5;
input int    FastEMA               = 20;
input int    SlowEMA               = 50;
input int    RSIPeriod              = 14;

//--- Protection settings (price distances, account-currency targets)
input double StopLossDistance      = 3.0;
input double TakeProfitDistance    = 4.0;
input double ProfitTargetMoney     = 2.0;
input double MaxDailyLossMoney     = 10.0;
input int    MaxSpreadPoints       = 100;
input int    SlippagePoints        = 30;

//--- Indicator handles and bar tracking
int fastHandle = INVALID_HANDLE;
int slowHandle = INVALID_HANDLE;
int rsiHandle  = INVALID_HANDLE;
datetime lastBar = 0;

//+------------------------------------------------------------------+
//| Persistent daily lock/equity keys                                |
//+------------------------------------------------------------------+
string DailyKey(const bool lockKey)
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   return StringFormat("VANTA_%I64d_%I64u_%04d%02d%02d_%s",
      AccountInfoInteger(ACCOUNT_LOGIN), MagicNumber,
      dt.year, dt.mon, dt.day, lockKey ? "LOCK" : "EQUITY");
}

//+------------------------------------------------------------------+
//| Count this EA's positions on the attached symbol                 |
//+------------------------------------------------------------------+
int CountPositions()
{
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; --i)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
         PositionGetInteger(POSITION_MAGIC) == (long)MagicNumber)
         ++count;
   }
   return count;
}

//+------------------------------------------------------------------+
//| Return the open basket direction: 1 buy, -1 sell, 0 empty/mixed  |
//+------------------------------------------------------------------+
int BasketDirection()
{
   int direction = 0;
   for(int i = PositionsTotal() - 1; i >= 0; --i)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol ||
         PositionGetInteger(POSITION_MAGIC) != (long)MagicNumber)
         continue;

      int current = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      if(direction == 0) direction = current;
      else if(direction != current) return 0;
   }
   return direction;
}

//+------------------------------------------------------------------+
//| Floating basket P/L (profit + swap; broker commission may differ) |
//+------------------------------------------------------------------+
double FloatingProfit()
{
   double total = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; --i)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
         PositionGetInteger(POSITION_MAGIC) == (long)MagicNumber)
      {
         total += PositionGetDouble(POSITION_PROFIT);
         total += PositionGetDouble(POSITION_SWAP);
      }
   }
   return total;
}

//+------------------------------------------------------------------+
//| Close only this EA's positions on the attached symbol            |
//+------------------------------------------------------------------+
bool CloseAllPositions()
{
   bool allClosed = true;
   for(int i = PositionsTotal() - 1; i >= 0; --i)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol ||
         PositionGetInteger(POSITION_MAGIC) != (long)MagicNumber)
         continue;

      bool requestOK = trade.PositionClose(ticket);
      uint retcode = trade.ResultRetcode();
      if(!requestOK || (retcode != TRADE_RETCODE_DONE &&
                        retcode != TRADE_RETCODE_DONE_PARTIAL))
      {
         allClosed = false;
         Print("VANTA close failed for #", ticket, ": ",
               trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
      }
   }
   return allClosed;
}

//+------------------------------------------------------------------+
//| Daily equity-loss lock (account-wide, includes other open trades) |
//+------------------------------------------------------------------+
bool DailyLossReached()
{
   string equityKey = DailyKey(false);
   string lockKey   = DailyKey(true);

   if(GlobalVariableCheck(lockKey)) return true;

   if(!GlobalVariableCheck(equityKey))
      GlobalVariableSet(equityKey, AccountInfoDouble(ACCOUNT_EQUITY));

   double startEquity = GlobalVariableGet(equityKey);
   double loss = startEquity - AccountInfoDouble(ACCOUNT_EQUITY);

   if(loss >= MaxDailyLossMoney)
   {
      GlobalVariableSet(lockKey, 1.0);
      Print("VANTA daily equity-loss limit reached. New entries locked for today.");
      return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| New-bar gate                                                     |
//+------------------------------------------------------------------+
bool IsNewBar()
{
   datetime barTime = iTime(_Symbol, SignalTimeframe, 0);
   if(barTime == 0 || barTime == lastBar) return false;
   lastBar = barTime;
   return true;
}

//+------------------------------------------------------------------+
//| Broker volume validation                                         |
//+------------------------------------------------------------------+
double ValidLotSize()
{
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double step   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(step <= 0.0 || LotSize < minLot || LotSize > maxLot) return 0.0;

   double volume = MathFloor(LotSize / step + 1e-8) * step;
   int digits = 2;
   if(step >= 1.0) digits = 0;
   else if(step >= 0.1) digits = 1;
   else if(step >= 0.01) digits = 2;
   else if(step >= 0.001) digits = 3;
   else digits = 4;
   return NormalizeDouble(volume, digits);
}

//+------------------------------------------------------------------+
//| Verify server execution, not just local request validation        |
//+------------------------------------------------------------------+
bool TradeRequestSucceeded(const bool requestOK)
{
   uint code = trade.ResultRetcode();
   bool done = (code == TRADE_RETCODE_DONE ||
                code == TRADE_RETCODE_DONE_PARTIAL ||
                code == TRADE_RETCODE_PLACED);
   if(!requestOK || !done)
   {
      Print("VANTA trade request failed: ", code, " ",
            trade.ResultRetcodeDescription());
      return false;
   }
   return true;
}

//+------------------------------------------------------------------+
//| Open BUY                                                         |
//+------------------------------------------------------------------+
void OpenBuy()
{
   double lot = ValidLotSize();
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(lot <= 0.0 || ask <= 0.0) return;

   double sl = NormalizeDouble(ask - StopLossDistance, _Digits);
   double tp = NormalizeDouble(ask + TakeProfitDistance, _Digits);
   TradeRequestSucceeded(trade.Buy(lot, _Symbol, 0.0, sl, tp, "VANTA BUY"));
}

//+------------------------------------------------------------------+
//| Open SELL                                                        |
//+------------------------------------------------------------------+
void OpenSell()
{
   double lot = ValidLotSize();
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(lot <= 0.0 || bid <= 0.0) return;

   double sl = NormalizeDouble(bid + StopLossDistance, _Digits);
   double tp = NormalizeDouble(bid - TakeProfitDistance, _Digits);
   TradeRequestSucceeded(trade.Sell(lot, _Symbol, 0.0, sl, tp, "VANTA SELL"));
}

//+------------------------------------------------------------------+
//| Initialization                                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   // Hard safety lock: this build refuses real-money accounts.
   if(AccountInfoInteger(ACCOUNT_TRADE_MODE) == ACCOUNT_TRADE_MODE_REAL)
   {
      Print("VANTA DEMO-ONLY BUILD: real-money accounts are blocked.");
      return INIT_FAILED;
   }

   if(LotSize <= 0.0 || MaxEntries < 1 || MaxEntries > 4 ||
      StopLossDistance <= 0.0 || TakeProfitDistance <= 0.0 ||
      ProfitTargetMoney <= 0.0 || MaxDailyLossMoney <= 0.0 ||
      FastEMA <= 0 || SlowEMA <= 0 || FastEMA >= SlowEMA ||
      RSIPeriod <= 0 || MaxSpreadPoints <= 0 || SlippagePoints < 0)
   {
      Print("Invalid VANTA input settings.");
      return INIT_PARAMETERS_INCORRECT;
   }

   // Four separate trades require a hedging account.
   if(AccountInfoInteger(ACCOUNT_MARGIN_MODE) != ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
   {
      Print("VANTA requires an MT5 hedging account for multiple entries.");
      return INIT_FAILED;
   }

   if(ValidLotSize() <= 0.0)
   {
      Print("Lot size is not supported by this symbol.");
      return INIT_PARAMETERS_INCORRECT;
   }

   trade.SetExpertMagicNumber(MagicNumber);
   trade.SetDeviationInPoints(SlippagePoints);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.SetAsyncMode(false);

   fastHandle = iMA(_Symbol, SignalTimeframe, FastEMA, 0, MODE_EMA, PRICE_CLOSE);
   slowHandle = iMA(_Symbol, SignalTimeframe, SlowEMA, 0, MODE_EMA, PRICE_CLOSE);
   rsiHandle  = iRSI(_Symbol, SignalTimeframe, RSIPeriod, PRICE_CLOSE);

   if(fastHandle == INVALID_HANDLE || slowHandle == INVALID_HANDLE ||
      rsiHandle == INVALID_HANDLE)
   {
      Print("VANTA indicator initialization failed.");
      return INIT_FAILED;
   }

   Print("VANTA QUICKSCALPER V1.20 initialized on ", _Symbol,
         ". DEMO ONLY. Max entries: ", MaxEntries);
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Main engine                                                      |
//+------------------------------------------------------------------+
void OnTick()
{
   int openCount = CountPositions();

   // Manage basket target on every tick, not only when a new candle forms.
   if(openCount > 0 && FloatingProfit() >= ProfitTargetMoney)
   {
      Print("VANTA basket target reached. Closing EA positions.");
      CloseAllPositions();
      return;
   }

   if(DailyLossReached())
   {
      if(openCount > 0) CloseAllPositions();
      return;
   }

   if(!IsNewBar()) return;
   if(openCount >= MaxEntries) return;

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(ask <= 0.0 || bid <= 0.0 || _Point <= 0.0) return;

   if((ask - bid) / _Point > MaxSpreadPoints) return;

   MqlRates rates[];
   double fast[], slow[], rsi[];
   ArraySetAsSeries(rates, true);
   ArraySetAsSeries(fast, true);
   ArraySetAsSeries(slow, true);
   ArraySetAsSeries(rsi, true);

   if(CopyRates(_Symbol, SignalTimeframe, 0, 3, rates) < 3) return;
   if(CopyBuffer(fastHandle, 0, 0, 3, fast) < 3) return;
   if(CopyBuffer(slowHandle, 0, 0, 3, slow) < 3) return;
   if(CopyBuffer(rsiHandle, 0, 0, 3, rsi) < 3) return;

   // Signals use the last fully closed candle (index 1).
   bool buySignal = (fast[1] > slow[1] &&
                     rates[1].low <= fast[1] &&
                     rates[1].close > fast[1] &&
                     rates[1].close > rates[1].open &&
                     rsi[1] > 50.0);

   bool sellSignal = (fast[1] < slow[1] &&
                      rates[1].high >= fast[1] &&
                      rates[1].close < fast[1] &&
                      rates[1].close < rates[1].open &&
                      rsi[1] < 50.0);

   int direction = BasketDirection();

   // Do not mix BUY and SELL positions inside the same basket.
   if(buySignal && (openCount == 0 || direction == 1))
      OpenBuy();
   else if(sellSignal && (openCount == 0 || direction == -1))
      OpenSell();
}

//+------------------------------------------------------------------+
//| Cleanup                                                          |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(fastHandle != INVALID_HANDLE) IndicatorRelease(fastHandle);
   if(slowHandle != INVALID_HANDLE) IndicatorRelease(slowHandle);
   if(rsiHandle  != INVALID_HANDLE) IndicatorRelease(rsiHandle);
   Print("VANTA QUICKSCALPER stopped. Reason: ", reason);
}
//+------------------------------------------------------------------+
