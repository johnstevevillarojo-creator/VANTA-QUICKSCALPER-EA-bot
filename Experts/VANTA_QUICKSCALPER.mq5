//+------------------------------------------------------------------+
//| VANTA QUICKSCALPER V2.00 - DEMO ONLY - M1 dual-stop breakout     |
//+------------------------------------------------------------------+
#property strict
#property version "2.00"
#property description "VANTA demo-only M1 dual pending breakout EA"
#include <Trade/Trade.mqh>
CTrade trade;

input double LotSize=0.01;
input ulong MagicNumber=27122026;
input int EntryBufferPoints=30;
input int PendingExpiryBars=3;
input double StopLossDistance=3.0;       // Gold price units
input double TrailActivationMoney=2.0;   // Account currency
input double TrailDistanceMoney=1.0;     // Account currency
input double MaxDailyLossMoney=10.0;     // Account-wide equity drawdown
input int MaxSpreadPoints=100;
input int SlippagePoints=30;
datetime lastBar=0;

string DailyKey(bool lockKey)
{
 MqlDateTime dt; TimeToStruct(TimeCurrent(),dt);
 return StringFormat("VANTA_%I64d_%I64u_%04d%02d%02d_%s",
  AccountInfoInteger(ACCOUNT_LOGIN),MagicNumber,dt.year,dt.mon,dt.day,lockKey?"LOCK":"EQUITY");
}
bool DailyLossReached()
{
 string e=DailyKey(false),l=DailyKey(true);
 if(GlobalVariableCheck(l)) return true;
 if(!GlobalVariableCheck(e)) GlobalVariableSet(e,AccountInfoDouble(ACCOUNT_EQUITY));
 if(GlobalVariableGet(e)-AccountInfoDouble(ACCOUNT_EQUITY)>=MaxDailyLossMoney)
 { GlobalVariableSet(l,1.0); Print("VANTA daily loss lock engaged."); return true; }
 return false;
}
bool IsNewM1Bar()
{
 datetime t=iTime(_Symbol,PERIOD_M1,0);
 if(t==0 || t==lastBar) return false; lastBar=t; return true;
}
double ValidLotSize()
{
 double mn=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN),mx=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
 double st=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
 if(st<=0 || LotSize<mn || LotSize>mx) return 0;
 double v=MathFloor(LotSize/st+1e-8)*st;
 int d=(st>=1?0:(st>=0.1?1:(st>=0.01?2:(st>=0.001?3:4))));
 return NormalizeDouble(v,d);
}
bool RequestOK(bool ok)
{
 uint rc=trade.ResultRetcode();
 if(!ok || (rc!=TRADE_RETCODE_DONE && rc!=TRADE_RETCODE_DONE_PARTIAL && rc!=TRADE_RETCODE_PLACED))
 { Print("VANTA request failed: ",rc," ",trade.ResultRetcodeDescription()); return false; }
 return true;
}
int CountPositions()
{
 int n=0;
 for(int i=PositionsTotal()-1;i>=0;--i)
 {
  ulong t=PositionGetTicket(i); if(!t) continue;
  if(PositionGetString(POSITION_SYMBOL)==_Symbol && PositionGetInteger(POSITION_MAGIC)==(long)MagicNumber) n++;
 }
 return n;
}
int CountPending()
{
 int n=0;
 for(int i=OrdersTotal()-1;i>=0;--i)
 {
  ulong t=OrderGetTicket(i); if(!t) continue;
  if(OrderGetString(ORDER_SYMBOL)!=_Symbol || OrderGetInteger(ORDER_MAGIC)!=(long)MagicNumber) continue;
  ENUM_ORDER_TYPE ty=(ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
  if(ty==ORDER_TYPE_BUY_STOP || ty==ORDER_TYPE_SELL_STOP) n++;
 }
 return n;
}
void CancelPending()
{
 for(int i=OrdersTotal()-1;i>=0;--i)
 {
  ulong t=OrderGetTicket(i); if(!t) continue;
  if(OrderGetString(ORDER_SYMBOL)!=_Symbol || OrderGetInteger(ORDER_MAGIC)!=(long)MagicNumber) continue;
  ENUM_ORDER_TYPE ty=(ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
  if(ty==ORDER_TYPE_BUY_STOP || ty==ORDER_TYPE_SELL_STOP)
   if(!trade.OrderDelete(t) || trade.ResultRetcode()!=TRADE_RETCODE_DONE)
    Print("VANTA pending cancel failed #",t,": ",trade.ResultRetcodeDescription());
 }
}
void ClosePositions()
{
 for(int i=PositionsTotal()-1;i>=0;--i)
 {
  ulong t=PositionGetTicket(i); if(!t) continue;
  if(PositionGetString(POSITION_SYMBOL)!=_Symbol || PositionGetInteger(POSITION_MAGIC)!=(long)MagicNumber) continue;
  if(!trade.PositionClose(t) || (trade.ResultRetcode()!=TRADE_RETCODE_DONE && trade.ResultRetcode()!=TRADE_RETCODE_DONE_PARTIAL))
   Print("VANTA close failed #",t,": ",trade.ResultRetcodeDescription());
 }
}
double MoneyToPrice(double money,double volume)
{
 double ts=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
 double tv=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_VALUE);
 if(ts<=0 || tv<=0 || volume<=0) return 0;
 return money/((tv/ts)*volume);
}
void ManagePosition()
{
 int positions=CountPositions();
 if(positions>0) CancelPending(); // first triggered side wins
 double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT),tick=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
 double bid=SymbolInfoDouble(_Symbol,SYMBOL_BID),ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
 if(point<=0 || tick<=0 || bid<=0 || ask<=0) return;
 double minGap=MathMax((int)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL),
                       (int)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_FREEZE_LEVEL))*point;
 for(int i=PositionsTotal()-1;i>=0;--i)
 {
  ulong t=PositionGetTicket(i); if(!t) continue;
  if(PositionGetString(POSITION_SYMBOL)!=_Symbol || PositionGetInteger(POSITION_MAGIC)!=(long)MagicNumber) continue;
  double pnl=PositionGetDouble(POSITION_PROFIT)+PositionGetDouble(POSITION_SWAP);
  if(pnl<TrailActivationMoney) continue;
  ENUM_POSITION_TYPE ty=(ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
  double vol=PositionGetDouble(POSITION_VOLUME),oldSL=PositionGetDouble(POSITION_SL),tp=PositionGetDouble(POSITION_TP);
  double gap=MoneyToPrice(TrailDistanceMoney,vol); if(gap<=0) continue;
  double sl=0; bool improve=false;
  if(ty==POSITION_TYPE_BUY)
  {
   sl=MathFloor((bid-MathMax(gap,minGap))/tick)*tick; sl=NormalizeDouble(sl,_Digits);
   improve=(oldSL==0 || sl>oldSL+tick*0.5);
  }
  else
  {
   sl=MathCeil((ask+MathMax(gap,minGap))/tick)*tick; sl=NormalizeDouble(sl,_Digits);
   improve=(oldSL==0 || sl<oldSL-tick*0.5);
  }
  if(improve && !trade.PositionModify(t,sl,tp))
   Print("VANTA trailing update failed #",t,": ",trade.ResultRetcodeDescription());
 }
}
void PlaceDualStops()
{
 double vol=ValidLotSize(),pt=SymbolInfoDouble(_Symbol,SYMBOL_POINT),tick=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
 double ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK),bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
 if(vol<=0 || pt<=0 || tick<=0 || ask<=0 || bid<=0) return;
 MqlRates r[]; ArraySetAsSeries(r,true);
 if(CopyRates(_Symbol,PERIOD_M1,0,2,r)<2) return;
 double minGap=((int)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL)+1)*pt;
 double buy=MathMax(r[1].high+EntryBufferPoints*pt,ask+minGap);
 double sell=MathMin(r[1].low-EntryBufferPoints*pt,bid-minGap);
 buy=NormalizeDouble(MathCeil(buy/tick)*tick,_Digits);
 sell=NormalizeDouble(MathFloor(sell/tick)*tick,_Digits);
 double bsl=NormalizeDouble(buy-StopLossDistance,_Digits),ssl=NormalizeDouble(sell+StopLossDistance,_Digits);
 datetime expiry=TimeCurrent()+PendingExpiryBars*PeriodSeconds(PERIOD_M1);
 bool b=trade.BuyStop(vol,buy,_Symbol,bsl,0.0,ORDER_TIME_SPECIFIED,expiry,"VANTA BUY STOP");
 RequestOK(b);
 bool s=trade.SellStop(vol,sell,_Symbol,ssl,0.0,ORDER_TIME_SPECIFIED,expiry,"VANTA SELL STOP");
 RequestOK(s);
 Print("VANTA dual stop orders submitted. Buy=",b," Sell=",s);
}
int OnInit()
{
 if(AccountInfoInteger(ACCOUNT_TRADE_MODE)==ACCOUNT_TRADE_MODE_REAL)
 { Print("VANTA DEMO-ONLY: real accounts are blocked."); return INIT_FAILED; }
 if(LotSize<=0 || EntryBufferPoints<0 || PendingExpiryBars<1 || StopLossDistance<=0 ||
    TrailActivationMoney<=0 || TrailDistanceMoney<=0 || MaxDailyLossMoney<=0 ||
    MaxSpreadPoints<=0 || SlippagePoints<0) return INIT_PARAMETERS_INCORRECT;
 if(ValidLotSize()<=0) { Print("Unsupported lot size for symbol."); return INIT_PARAMETERS_INCORRECT; }
 trade.SetExpertMagicNumber(MagicNumber); trade.SetDeviationInPoints(SlippagePoints);
 trade.SetTypeFillingBySymbol(_Symbol); trade.SetAsyncMode(false);
 Print("VANTA QUICKSCALPER V2.00 DEMO initialized: M1 dual pending, max one position.");
 return INIT_SUCCEEDED;
}
// React to a fill event immediately and request cancellation of the sibling order.
void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
{
 if(trans.type!=TRADE_TRANSACTION_DEAL_ADD || trans.deal==0) return;
 if(!HistoryDealSelect(trans.deal)) return;
 if(HistoryDealGetString(trans.deal,DEAL_SYMBOL)!=_Symbol) return;
 if(HistoryDealGetInteger(trans.deal,DEAL_MAGIC)!=(long)MagicNumber) return;
 ENUM_DEAL_ENTRY entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(trans.deal,DEAL_ENTRY);
 if(entry==DEAL_ENTRY_IN || entry==DEAL_ENTRY_INOUT) CancelPending();
}

void OnTick()
{
 ManagePosition();
 if(DailyLossReached()) { CancelPending(); ClosePositions(); return; }
 if(CountPositions()>0) return;
 double ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK),bid=SymbolInfoDouble(_Symbol,SYMBOL_BID),pt=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
 if(ask<=0 || bid<=0 || pt<=0 || (ask-bid)/pt>MaxSpreadPoints) return;
 if(CountPending()>0 || !IsNewM1Bar()) return;
 PlaceDualStops();
}
void OnDeinit(const int reason) { Print("VANTA QUICKSCALPER V2.00 stopped. Reason: ",reason); }
//+------------------------------------------------------------------+
