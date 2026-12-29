//+------------------------------------------------------------------+
//| RangeDia_MovimentoRestante_WIN.mq5 v1.12                         |
//| v1.12: OnCalculate leve (incremental, D1 1x/dia, OR direto M15,  |
//| estatistica desligada por padrao, painel com throttle).          |
//| v1.12: legendas OR15/OR30 sem sobreposicao; niveis iguais viram OR15/OR30.                                |
//| ADR, range consumido, PDH/PDL, opening range 15/30, painel.      |
//| Sigma e aproximacao declarada: ADR/1.596 (range esperado normal).|
//| Nao e o sigma do StdDev; comparar, nao substituir.               |
//+------------------------------------------------------------------+
#property copyright "Gean Machado"
#property version   "1.12"
#property indicator_chart_window
#property indicator_buffers 10
#property indicator_plots   10
#property indicator_label1  "PDH"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrRed
#property indicator_label2  "PDL"
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrLimeGreen
#property indicator_label3  "OR15 max"
#property indicator_type3   DRAW_LINE
#property indicator_color3  clrBlack
#property indicator_label4  "OR15 min"
#property indicator_type4   DRAW_LINE
#property indicator_color4  clrBlack
#property indicator_label5  "OR30 max"
#property indicator_type5   DRAW_LINE
#property indicator_color5  clrBlack
#property indicator_label6  "OR30 min"
#property indicator_type6   DRAW_LINE
#property indicator_color6  clrBlack
#property indicator_label7  "ADR topo (abertura+ADR/2)"
#property indicator_type7   DRAW_LINE
#property indicator_color7  clrGray
#property indicator_label8  "ADR fundo (abertura-ADR/2)"
#property indicator_type8   DRAW_LINE
#property indicator_color8  clrGray
#property indicator_label9  "ADR cheio topo (abertura+ADR)"
#property indicator_type9   DRAW_LINE
#property indicator_color9  clrDarkGray
#property indicator_label10 "ADR cheio fundo (abertura-ADR)"
#property indicator_type10  DRAW_LINE
#property indicator_color10 clrDarkGray

input int InpAdrDays   = 14;   // dias do ADR (exclui o dia corrente)
input int InpOpenHour  = 9;    // hora de abertura da sessao
input int InpOpenMin   = 0;    // minuto de abertura
input bool InpShowLineNames = true; // nome de cada linha a direita
input int InpLabelOffsetBars = 3; // barras a direita do ultimo candle
input bool InpPrintStats = false; // estatistica no Experts (trava alguns segundos ao carregar)
input int InpRefreshMs = 500;     // intervalo minimo do painel/legendas
input int InpMaxBars   = 10000; // teto de historico (alinhado ao inicio do dia)

double B1[],B2[],B3[],B4[],B5[],B6[],B7[],B8[],B9[],B10[];
string PREFIX = "RANGEWIN_";
double g_adr=0,g_used=0,g_dayRange=0,g_sigma=0,g_remainUp=0,g_remainDn=0;
double g_lineVal[10]; datetime g_lastTime=0;

int OnInit()
{
   SetIndexBuffer(0,B1,INDICATOR_DATA); SetIndexBuffer(1,B2,INDICATOR_DATA);
   SetIndexBuffer(2,B3,INDICATOR_DATA); SetIndexBuffer(3,B4,INDICATOR_DATA);
   SetIndexBuffer(4,B5,INDICATOR_DATA); SetIndexBuffer(5,B6,INDICATOR_DATA);
   SetIndexBuffer(6,B7,INDICATOR_DATA); SetIndexBuffer(7,B8,INDICATOR_DATA);
   SetIndexBuffer(8,B9,INDICATOR_DATA); SetIndexBuffer(9,B10,INDICATOR_DATA);
   for(int p=0;p<10;p++) PlotIndexSetDouble(p,PLOT_EMPTY_VALUE,EMPTY_VALUE);
   IndicatorSetString(INDICATOR_SHORTNAME,"Range do Dia WIN");
   return INIT_SUCCEEDED;
}
void OnDeinit(const int reason){ ObjectsDeleteAll(0,PREFIX); }

datetime DayStart(datetime t)
{
   MqlDateTime dt; TimeToStruct(t,dt);
   dt.hour=0; dt.min=0; dt.sec=0;
   return StructToTime(dt);
}
int MinutesOfDay(datetime t){ MqlDateTime dt; TimeToStruct(t,dt); return dt.hour*60+dt.min; }

// quantidade de barras D1 anteriores ao dia d (busca binaria)
int DaysBefore(const MqlRates &daily[], int nd, datetime d)
{
   int lo=0, hi=nd;
   while(lo<hi){ int mid=(lo+hi)/2; if(DayStart(daily[mid].time)<d) lo=mid+1; else hi=mid; }
   return lo;
}

void OnChartEvent(const int id,const long &lparam,const double &dparam,const string &sparam)
{
   if(id==CHARTEVENT_CHART_CHANGE && g_lastTime>0) LineNames();
}

void LineNames()
{
   string names[10]={"PDH","PDL","OR15 max","OR15 min","OR30 max","OR30 min","ADR/2 topo","ADR/2 fundo","ADR cheio topo","ADR cheio fundo"};
   color cols[10]={clrRed,clrLimeGreen,clrBlack,clrBlack,clrBlack,clrBlack,clrGray,clrGray,clrDarkGray,clrDarkGray};
   datetime t=g_lastTime+(datetime)(InpLabelOffsetBars*PeriodSeconds(_Period));
   double labelPrice[10]; bool active[10];
   for(int i=0;i<10;i++){ labelPrice[i]=g_lineVal[i]; active[i]=(g_lineVal[i]>0 && g_lineVal[i]!=EMPTY_VALUE); }
   double priceRange=ChartGetDouble(0,CHART_PRICE_MAX)-ChartGetDouble(0,CHART_PRICE_MIN);
   double minGap=MathMax(22*_Point, priceRange*0.034); // altura da fonte 9 + respiro, na escala atual
   // OR15 e OR30 no mesmo nivel: uma legenda so, sem texto sobreposto.
   if(active[2] && active[4] && MathAbs(labelPrice[2]-labelPrice[4])<minGap*0.75)
   { names[2]="OR15/OR30 max"; labelPrice[2]=(labelPrice[2]+labelPrice[4])/2; active[4]=false; }
   if(active[3] && active[5] && MathAbs(labelPrice[3]-labelPrice[5])<minGap*0.75)
   { names[3]="OR15/OR30 min"; labelPrice[3]=(labelPrice[3]+labelPrice[5])/2; active[5]=false; }
   // Ordena as legendas ativas por preco e impoe distancia minima entre vizinhas.
   int order[10]; int n=0;
   for(int i=0;i<10;i++) if(active[i]) order[n++]=i;
   for(int a=0;a<n;a++) for(int b=a+1;b<n;b++)
      if(labelPrice[order[b]]>labelPrice[order[a]]){ int tmp=order[a]; order[a]=order[b]; order[b]=tmp; }
   for(int k=1;k<n;k++)
   {
      int prev=order[k-1], cur=order[k];
      if(labelPrice[prev]-labelPrice[cur]<minGap) labelPrice[cur]=labelPrice[prev]-minGap;
   }
   for(int k=n-2;k>=0;k--)
   {
      int cur=order[k], next=order[k+1];
      if(labelPrice[cur]-labelPrice[next]<minGap) labelPrice[cur]=labelPrice[next]+minGap;
   }
   for(int i=0;i<10;i++)
   {
      string name=PREFIX+"NAME_"+IntegerToString(i);
      if(!InpShowLineNames || !active[i]){ ObjectDelete(0,name); continue; }
      if(ObjectFind(0,name)<0) ObjectCreate(0,name,OBJ_TEXT,0,t,labelPrice[i]);
      ObjectSetInteger(0,name,OBJPROP_TIME,t);
      ObjectSetDouble(0,name,OBJPROP_PRICE,labelPrice[i]);
      ObjectSetString(0,name,OBJPROP_TEXT," "+names[i]);
      ObjectSetString(0,name,OBJPROP_FONT,"Consolas");
      ObjectSetInteger(0,name,OBJPROP_FONTSIZE,9);
      ObjectSetInteger(0,name,OBJPROP_COLOR,cols[i]);
      ObjectSetInteger(0,name,OBJPROP_ANCHOR,ANCHOR_LEFT); // centro vertical: a separacao vem de labelPrice
      ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
   }
}
void Panel()
{
   string lines[6];
   lines[0] = StringFormat("ADR %d d: %.0f pts", InpAdrDays, g_adr/_Point);
   lines[1] = StringFormat("Range hoje: %.0f pts (%.0f%% do ADR)", g_dayRange/_Point, g_used);
   lines[2] = StringFormat("Sigma aprox (ADR/1.596): %.0f pts", g_sigma/_Point);
   lines[3] = StringFormat("Restante p/ ADR topo: %.0f pts", g_remainUp/_Point);
   lines[4] = StringFormat("Restante p/ ADR fundo: %.0f pts", g_remainDn/_Point);
   lines[5] = (g_used>=100 ? "Range do dia ja consumiu o ADR" :
               g_used>=80  ? "Range avancado: alvo curto" : "Range com folga vs ADR");
   for(int i=0;i<6;i++)
   {
      string name = PREFIX+"LBL_"+IntegerToString(i);
      if(ObjectFind(0,name)<0) ObjectCreate(0,name,OBJ_LABEL,0,0,0);
      ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_LEFT_UPPER);
      ObjectSetInteger(0,name,OBJPROP_XDISTANCE,10);
      ObjectSetInteger(0,name,OBJPROP_YDISTANCE,18+i*14);
      ObjectSetInteger(0,name,OBJPROP_FONTSIZE,9);
      ObjectSetString(0,name,OBJPROP_FONT,"Consolas");
      ObjectSetInteger(0,name,OBJPROP_COLOR, i==5 ? (g_used>=80?clrYellow:clrLimeGreen) : clrWhite);
      ObjectSetString(0,name,OBJPROP_TEXT,lines[i]);
      ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
   }
}


// OR15/OR30 sempre das barras M15, independente do timeframe do grafico.
// Sem isso, no H1 a barra das 9h cobre 9h-10h e o "OR15" vira a primeira hora.
bool OpeningRangeM15(datetime day, int openMin,
                     double &or15h, double &or15l, double &or30h, double &or30l)
{
   // Cache do dia corrente por bloco de 15 min: OR de hoje atualiza ao
   // fechar cada barra M15, sem CopyRates a cada tick.
   static datetime cacheDay=0; static int cacheBucket=-1;
   static double c15h=0,c15l=0,c30h=0,c30l=0;
   bool isToday=(day==DayStart(TimeCurrent()));
   int bucket=isToday ? MathMin(2,MathMax(0,(MinutesOfDay(TimeCurrent())-openMin)/15)) : -1;
   if(isToday && cacheDay==day && cacheBucket==bucket)
   { or15h=c15h; or15l=c15l; or30h=c30h; or30l=c30l; return or30h>0; }
   or15h=or15l=or30h=or30l=0;
   datetime start = day + openMin*60;
   MqlRates r[];
   int n = CopyRates(_Symbol,PERIOD_M15,start,start+29*60,r);
   for(int k=0;k<n;k++)
   {
      int mod = (int)((r[k].time-start)/60);
      if(mod<0 || mod>=30) continue;
      if(or30h==0||r[k].high>or30h) or30h=r[k].high;
      if(or30l==0||r[k].low<or30l)  or30l=r[k].low;
      if(mod<15){
         if(or15h==0||r[k].high>or15h) or15h=r[k].high;
         if(or15l==0||r[k].low<or15l)  or15l=r[k].low;
      }
   }
   if(isToday){ cacheDay=day; cacheBucket=bucket; c15h=or15h; c15l=or15l; c30h=or30h; c30l=or30l; }
   return or30h>0;
}

// Comparativo ORB 5/15/30/60, sempre em barras M5 (independe do timeframe
// do grafico). Por dia e duracao conta somente o PRIMEIRO rompimento:
// fechamento alem do extremo depois de encerrado o range. Alvo = abertura
// +/- ADR/2. A corrida alvo x stop so entra quando o alvo ainda estava a
// frente no fechamento do rompimento; alvo e stop no mesmo candle M5
// contam como ambiguo (sequencia intrabar desconhecida), nao como acerto.
// Stop de referencia: extremo oposto do range e ponto medio do range.
// Sao distancias de referencia declaradas, nao o stop operacional dele.
void PrintOrbComparison(const MqlRates &daily[], const int nd, const int openMin)
{
   MqlRates m5[];
   int n5 = CopyRates(_Symbol,PERIOD_M5,0,250000,m5);
   if(n5<1000){ Print("  ORB 5/15/30/60: historico M5 insuficiente (",n5," barras)"); return; }
   int dur[4]={5,15,30,60};
   int valid[4],brkUp[4],brkDn[4],noBrk[4],ahead[4],hitAhead[4];
   int tgtFirstOpp[4],stopFirstOpp[4],ambOpp[4],neitherOpp[4];
   int tgtFirstMid[4],stopFirstMid[4],ambMid[4],neitherMid[4];
   double sumSize[4],sumBrkMin[4],sumDistTgt[4],sumDistOpp[4],sumDistMid[4],sumMFE[4],sumMAE[4];
   ArrayInitialize(valid,0); ArrayInitialize(brkUp,0); ArrayInitialize(brkDn,0);
   ArrayInitialize(noBrk,0); ArrayInitialize(ahead,0); ArrayInitialize(hitAhead,0);
   ArrayInitialize(tgtFirstOpp,0); ArrayInitialize(stopFirstOpp,0);
   ArrayInitialize(ambOpp,0); ArrayInitialize(neitherOpp,0);
   ArrayInitialize(tgtFirstMid,0); ArrayInitialize(stopFirstMid,0);
   ArrayInitialize(ambMid,0); ArrayInitialize(neitherMid,0);
   ArrayInitialize(sumSize,0); ArrayInitialize(sumBrkMin,0); ArrayInitialize(sumDistTgt,0);
   ArrayInitialize(sumDistOpp,0); ArrayInitialize(sumDistMid,0);
   ArrayInitialize(sumMFE,0); ArrayInitialize(sumMAE,0);
   datetime today = DayStart(TimeCurrent());
   int i=0;
   while(i<n5)
   {
      datetime d=DayStart(m5[i].time); int j=i;
      while(j<n5 && DayStart(m5[j].time)==d) j++;
      if(d<today)
      {
         int start=-1;
         for(int k=i;k<j;k++) if(MinutesOfDay(m5[k].time)>=openMin){ start=k; break; }
         double adr=0,sum=0; int cnt=0;
         for(int k=DaysBefore(daily,nd,d)-1;k>=0 && cnt<InpAdrDays;k--,cnt++)
            sum+=daily[k].high-daily[k].low;
         if(cnt>=InpAdrDays) adr=sum/cnt;
         if(start>=0 && adr>0 && MinutesOfDay(m5[start].time)==openMin)
         {
            double dayOpen=m5[start].open;
            for(int t=0;t<4;t++)
            {
               double orH=0,orL=0; int lastMod=-1;
               for(int k=start;k<j;k++)
               {
                  int mod=MinutesOfDay(m5[k].time)-openMin;
                  if(mod>=dur[t]) break;
                  if(orH==0||m5[k].high>orH) orH=m5[k].high;
                  if(orL==0||m5[k].low<orL)  orL=m5[k].low;
                  lastMod=mod;
               }
               if(orH<=0 || lastMod!=dur[t]-5) continue; // range incompleto no dia
               valid[t]++; sumSize[t]+=(orH-orL);
               int idx=-1,dir=0;
               for(int k=start;k<j;k++)
               {
                  int mod=MinutesOfDay(m5[k].time)-openMin;
                  if(mod<dur[t]) continue;
                  if(m5[k].close>orH){ idx=k; dir=1; break; }
                  if(m5[k].close<orL){ idx=k; dir=-1; break; }
               }
               if(idx<0){ noBrk[t]++; continue; }
               if(dir>0) brkUp[t]++; else brkDn[t]++;
               sumBrkMin[t]+=MinutesOfDay(m5[idx].time)-openMin;
               double entry=m5[idx].close;
               double target=dayOpen+dir*adr/2;
               double opp=(dir>0?orL:orH);
               double mid=(orH+orL)/2;
               sumDistOpp[t]+=MathAbs(entry-opp);
               sumDistMid[t]+=MathAbs(entry-mid);
               bool isAhead=(dir>0 ? entry<target : entry>target);
               double mfe=0,mae=0;
               int raceOpp=0,raceMid=0; // 1 alvo primeiro, -1 stop primeiro, 2 ambiguo
               for(int k=idx+1;k<j;k++)
               {
                  double fav=(dir>0 ? m5[k].high-entry : entry-m5[k].low);
                  double adv=(dir>0 ? entry-m5[k].low  : m5[k].high-entry);
                  if(fav>mfe) mfe=fav;
                  if(adv>mae) mae=adv;
                  if(isAhead)
                  {
                     bool hitT=(dir>0 ? m5[k].high>=target : m5[k].low<=target);
                     bool hitO=(dir>0 ? m5[k].low<=opp     : m5[k].high>=opp);
                     bool hitM=(dir>0 ? m5[k].low<=mid     : m5[k].high>=mid);
                     if(raceOpp==0 && (hitT||hitO)) raceOpp=(hitT&&hitO)?2:(hitT?1:-1);
                     if(raceMid==0 && (hitT||hitM)) raceMid=(hitT&&hitM)?2:(hitT?1:-1);
                  }
               }
               sumMFE[t]+=mfe; sumMAE[t]+=mae;
               if(isAhead)
               {
                  ahead[t]++; sumDistTgt[t]+=MathAbs(target-entry);
                  bool reached=(dir>0 ? entry+mfe>=target : entry-mfe<=target);
                  if(reached) hitAhead[t]++;
                  if(raceOpp==1) tgtFirstOpp[t]++; else if(raceOpp==-1) stopFirstOpp[t]++;
                  else if(raceOpp==2) ambOpp[t]++; else neitherOpp[t]++;
                  if(raceMid==1) tgtFirstMid[t]++; else if(raceMid==-1) stopFirstMid[t]++;
                  else if(raceMid==2) ambMid[t]++; else neitherMid[t]++;
               }
            }
         }
      }
      i=j;
   }
   Print("  ORB 5/15/30/60 (M5, primeiro rompimento do dia, fechamento alem do extremo):");
   for(int t=0;t<4;t++)
   {
      int brk=brkUp[t]+brkDn[t];
      Print(StringFormat("  OR%d: dias %d | rompeu %d (alta %d, baixa %d, sem rompimento %d) | tamanho medio %.0f pts | rompimento medio %.0f min apos abertura",
         dur[t],valid[t],brk,brkUp[t],brkDn[t],noBrk[t],
         valid[t]>0?sumSize[t]/valid[t]/_Point:0,
         brk>0?sumBrkMin[t]/brk:0));
      Print(StringFormat("       alvo ADR/2 a frente %d/%d (%.1f%%), chegou %d (%.1f%% dos a frente) | distancia media ao alvo %.0f pts, ao extremo oposto %.0f, ao ponto medio %.0f",
         ahead[t],brk,brk>0?100.0*ahead[t]/brk:0,
         hitAhead[t],ahead[t]>0?100.0*hitAhead[t]/ahead[t]:0,
         ahead[t]>0?sumDistTgt[t]/ahead[t]/_Point:0,
         brk>0?sumDistOpp[t]/brk/_Point:0,
         brk>0?sumDistMid[t]/brk/_Point:0));
      Print(StringFormat("       alvo x extremo oposto: alvo primeiro %d (%.1f%%), stop primeiro %d (%.1f%%), mesmo candle %d, nenhum %d | alvo x ponto medio: alvo primeiro %d (%.1f%%), stop primeiro %d (%.1f%%), mesmo candle %d, nenhum %d",
         tgtFirstOpp[t],ahead[t]>0?100.0*tgtFirstOpp[t]/ahead[t]:0,
         stopFirstOpp[t],ahead[t]>0?100.0*stopFirstOpp[t]/ahead[t]:0,
         ambOpp[t],neitherOpp[t],
         tgtFirstMid[t],ahead[t]>0?100.0*tgtFirstMid[t]/ahead[t]:0,
         stopFirstMid[t],ahead[t]>0?100.0*stopFirstMid[t]/ahead[t]:0,
         ambMid[t],neitherMid[t]));
      Print(StringFormat("       MFE medio apos rompimento %.0f pts | MAE medio %.0f pts (do fechamento do rompimento, barras seguintes)",
         brk>0?sumMFE[t]/brk/_Point:0, brk>0?sumMAE[t]/brk/_Point:0));
   }
   Print("  Nota ORB: dias validos podem diferir por duracao (range incompleto) e do bloco acima (timeframe do grafico); frequencia nao e expectancy sem custo e sem a regra de saida dele.");
}

int OnCalculate(const int rates_total,const int prev_calculated,
                const datetime &time[],const double &open[],
                const double &high[],const double &low[],
                const double &close[],const long &tick_volume[],
                const long &volume[],const int &spread[])
{
   if(rates_total<10) return 0;
   if(prev_calculated>rates_total) return 0; // historico deslocou: recalcula tudo
   static MqlRates daily[]; static int nd=0; static datetime dailyDay=0;
   datetime lastDay = DayStart(time[rates_total-1]);
   if(prev_calculated==0 || lastDay!=dailyDay) // D1 uma vez por dia
   {
      nd = CopyRates(_Symbol,PERIOD_D1,0,1000,daily);
      if(nd < InpAdrDays+2){ dailyDay=0; return prev_calculated; }
      dailyDay = lastDay;
   }
   if(prev_calculated==0)
   { MqlRates probe[]; if(CopyRates(_Symbol,PERIOD_M15,0,2,probe)<2) return 0; }
   int openMin = InpOpenHour*60+InpOpenMin;

   datetime curDay = 0;
   double pdh=0,pdl=0,adr=0,dayOpen=0,dayHigh=0,dayLow=0;
   double or15h=0,or15l=0,or30h=0,or30l=0;
   int first=0, start=0;
   if(prev_calculated==0)
   {
      first = MathMax(0, rates_total - InpMaxBars);
      while(first>0 && DayStart(time[first])==DayStart(time[first-1])) first--;
      for(int i=0;i<first;i++){B1[i]=B2[i]=B3[i]=B4[i]=B5[i]=B6[i]=B7[i]=B8[i]=B9[i]=B10[i]=EMPTY_VALUE;}
      start = first;
   }
   else
   {  // so o dia da ultima barra ja calculada em diante
      first = MathMax(0, rates_total - InpMaxBars);
      start = prev_calculated-1;
      while(start>0 && DayStart(time[start])==DayStart(time[start-1])) start--;
   }
   for(int i=start;i<rates_total;i++)
   {
      datetime d = DayStart(time[i]);
      if(d != curDay)
      {
         curDay=d; dayOpen=0; dayHigh=0; dayLow=0; pdh=pdl=adr=0;
         int k = DaysBefore(daily,nd,d)-1;
         if(k>=0){ pdh=daily[k].high; pdl=daily[k].low; }
         double sum=0; int cnt=0;
         for(; k>=0 && cnt<InpAdrDays; k--,cnt++) sum += daily[k].high-daily[k].low;
         if(cnt>0) adr=sum/cnt;
         OpeningRangeM15(d,openMin,or15h,or15l,or30h,or30l);
      }
      int mod = MinutesOfDay(time[i]) - openMin;
      if(mod<0){ B1[i]=B2[i]=B3[i]=B4[i]=B5[i]=B6[i]=B7[i]=B8[i]=B9[i]=B10[i]=EMPTY_VALUE; continue; } // pre-abertura fora da sessao
      if(dayOpen==0){ dayOpen=open[i]; dayHigh=high[i]; dayLow=low[i]; }
      dayHigh=MathMax(dayHigh,high[i]); dayLow=MathMin(dayLow,low[i]);
      B1[i]= pdh>0?pdh:EMPTY_VALUE; B2[i]= pdl>0?pdl:EMPTY_VALUE;
      B3[i]= (mod>=15&&or15h>0)?or15h:EMPTY_VALUE;
      B4[i]= (mod>=15&&or15l>0)?or15l:EMPTY_VALUE;
      B5[i]= (mod>=30&&or30h>0)?or30h:EMPTY_VALUE;
      B6[i]= (mod>=30&&or30l>0)?or30l:EMPTY_VALUE;
      B7[i]= adr>0?dayOpen+adr/2:EMPTY_VALUE;
      B8[i]= adr>0?dayOpen-adr/2:EMPTY_VALUE;
      B9[i]= adr>0?dayOpen+adr:EMPTY_VALUE;
      B10[i]= adr>0?dayOpen-adr:EMPTY_VALUE;
      if(i==rates_total-1)
      {
         g_adr=adr; g_dayRange=dayHigh-dayLow;
         g_used= adr>0? g_dayRange/adr*100:0;
         g_sigma= adr/1.596;
         g_remainUp= MathMax(0,(dayOpen+adr/2)-close[i]);
         g_remainDn= MathMax(0,close[i]-(dayOpen-adr/2));
         g_lastTime=time[i];
         g_lineVal[0]=B1[i]; g_lineVal[1]=B2[i]; g_lineVal[2]=B3[i]; g_lineVal[3]=B4[i];
         g_lineVal[4]=B5[i]; g_lineVal[5]=B6[i]; g_lineVal[6]=B7[i]; g_lineVal[7]=B8[i]; g_lineVal[8]=B9[i]; g_lineVal[9]=B10[i];
      }
   }
   static bool statsDone=false;
   if(InpPrintStats && prev_calculated==0 && !statsDone)
   {
      statsDone=true;
      string names[10]={"PDH","PDL","OR15 max","OR15 min","OR30 max","OR30 min","ADR/2 topo","ADR/2 fundo","ADR cheio topo","ADR cheio fundo"};
      int act[10]={0,0,15,15,30,30,0,0,0,0};
      int days=0; int touch[10]; double firstMin[10];
      ArrayInitialize(touch,0); ArrayInitialize(firstMin,0);
      int dirUp=0,dirDn=0,bothHalf=0,neitherHalf=0;
      int or15Up=0,or15UpPdh=0,or15UpAdr=0,or15Dn=0,or15DnPdl=0,or15DnAdr=0;
      int pdhBreak=0,pdhAdr=0,pdlBreak=0,pdlAdr=0;
      // alvo ainda a frente no fechamento do rompimento (sem isso, alvo ja
      // superado conta como "chegou depois" e infla a continuacao)
      int orUpPdhAhead=0,orUpPdhHit=0,orUpAdrAhead=0,orUpAdrHit=0;
      int orDnPdlAhead=0,orDnPdlHit=0,orDnAdrAhead=0,orDnAdrHit=0;
      int pdhAdrAhead=0,pdhAdrHit=0,pdlAdrAhead=0,pdlAdrHit=0;
      int i=first;
      while(i<rates_total)
      {
         datetime d=DayStart(time[i]); int j=i;
         while(j<rates_total && DayStart(time[j])==d) j++;
         // niveis finais do dia e abertura
         double lvl[10]; double dOpen=0;
         for(int k=i;k<j;k++) if(MinutesOfDay(time[k])>=openMin){ dOpen=open[k]; break; }
         lvl[0]=B1[j-1]; lvl[1]=B2[j-1]; lvl[2]=B3[j-1]; lvl[3]=B4[j-1]; lvl[4]=B5[j-1];
         lvl[5]=B6[j-1]; lvl[6]=B7[j-1]; lvl[7]=B8[j-1]; lvl[8]=B9[j-1]; lvl[9]=B10[j-1];
         if(dOpen>0 && lvl[6]!=EMPTY_VALUE && d<DayStart(TimeCurrent()))
         {
            days++;
            bool tHalfUp=false,tHalfDn=false;
            for(int L=0;L<10;L++)
            {
               if(lvl[L]==EMPTY_VALUE || lvl[L]<=0) continue;
               bool upper=(L%2==0);
               for(int k=i;k<j;k++)
               {
                  int mod=MinutesOfDay(time[k])-openMin;
                  if(mod<act[L]) continue;
                  bool hit=upper ? high[k]>=lvl[L] : low[k]<=lvl[L];
                  if(hit){ touch[L]++; firstMin[L]+=mod; if(L==6)tHalfUp=true; if(L==7)tHalfDn=true; break; }
               }
            }
            if(tHalfUp&&tHalfDn)bothHalf++; else if(!tHalfUp&&!tHalfDn)neitherHalf++;
            // direcional: toca ADR cheio e fecha alem do ADR/2 do mesmo lado
            double dClose=close[j-1];
            if(lvl[8]!=EMPTY_VALUE && dClose>lvl[6]) { for(int k=i;k<j;k++) if(high[k]>=lvl[8]){dirUp++;break;} }
            if(lvl[9]!=EMPTY_VALUE && dClose<lvl[7]) { for(int k=i;k<j;k++) if(low[k]<=lvl[9]){dirDn++;break;} }
            // condicionais de sequencia: rompimento = fechamento alem da linha,
            // depois do horario em que a linha passa a existir
            int idxOrUp=-1,idxOrDn=-1,idxPdh=-1,idxPdl=-1;
            for(int k=i;k<j;k++)
            {
               int mod=MinutesOfDay(time[k])-openMin;
               if(mod>=15 && idxOrUp<0 && lvl[2]!=EMPTY_VALUE && close[k]>lvl[2]) idxOrUp=k;
               if(mod>=15 && idxOrDn<0 && lvl[3]!=EMPTY_VALUE && close[k]<lvl[3]) idxOrDn=k;
               if(idxPdh<0 && lvl[0]!=EMPTY_VALUE && close[k]>lvl[0]) idxPdh=k;
               if(idxPdl<0 && lvl[1]!=EMPTY_VALUE && close[k]<lvl[1]) idxPdl=k;
            }
            if(idxOrUp>=0){ or15Up++;
               for(int k=idxOrUp+1;k<j;k++) if(lvl[0]!=EMPTY_VALUE && high[k]>=lvl[0]){or15UpPdh++;break;}
               for(int k=idxOrUp+1;k<j;k++) if(high[k]>=lvl[6]){or15UpAdr++;break;}
               if(lvl[0]!=EMPTY_VALUE && close[idxOrUp]<lvl[0]){ orUpPdhAhead++;
                  for(int k=idxOrUp+1;k<j;k++) if(high[k]>=lvl[0]){orUpPdhHit++;break;} }
               if(close[idxOrUp]<lvl[6]){ orUpAdrAhead++;
                  for(int k=idxOrUp+1;k<j;k++) if(high[k]>=lvl[6]){orUpAdrHit++;break;} } }
            if(idxOrDn>=0){ or15Dn++;
               for(int k=idxOrDn+1;k<j;k++) if(lvl[1]!=EMPTY_VALUE && low[k]<=lvl[1]){or15DnPdl++;break;}
               for(int k=idxOrDn+1;k<j;k++) if(low[k]<=lvl[7]){or15DnAdr++;break;}
               if(lvl[1]!=EMPTY_VALUE && close[idxOrDn]>lvl[1]){ orDnPdlAhead++;
                  for(int k=idxOrDn+1;k<j;k++) if(low[k]<=lvl[1]){orDnPdlHit++;break;} }
               if(close[idxOrDn]>lvl[7]){ orDnAdrAhead++;
                  for(int k=idxOrDn+1;k<j;k++) if(low[k]<=lvl[7]){orDnAdrHit++;break;} } }
            if(idxPdh>=0){ pdhBreak++;
               for(int k=idxPdh+1;k<j;k++) if(high[k]>=lvl[6]){pdhAdr++;break;}
               if(close[idxPdh]<lvl[6]){ pdhAdrAhead++;
                  for(int k=idxPdh+1;k<j;k++) if(high[k]>=lvl[6]){pdhAdrHit++;break;} } }
            if(idxPdl>=0){ pdlBreak++;
               for(int k=idxPdl+1;k<j;k++) if(low[k]<=lvl[7]){pdlAdr++;break;}
               if(close[idxPdl]>lvl[7]){ pdlAdrAhead++;
                  for(int k=idxPdl+1;k<j;k++) if(low[k]<=lvl[7]){pdlAdrHit++;break;} } }
         }
         i=j;
      }
      Print("RangeDia estatistica ",_Symbol," ",EnumToString(_Period)," dias=",days," ADR=",InpAdrDays,"d abertura=",InpOpenHour,":",InpOpenMin);
      for(int L=0;L<10;L++)
         Print(StringFormat("  %-15s tocou %4d/%d dias (%5.1f%%) primeiro toque medio %s",
            names[L],touch[L],days,days>0?100.0*touch[L]/days:0,
            touch[L]>0?StringFormat("%.0f min apos abertura",firstMin[L]/touch[L]):"-"));
      Print(StringFormat("  ADR/2 ambos os lados: %d dias (%.1f%%) | nenhum lado: %d (%.1f%%)",
         bothHalf,days>0?100.0*bothHalf/days:0,neitherHalf,days>0?100.0*neitherHalf/days:0));
      Print(StringFormat("  Direcional ADR cheio com fechamento alem do ADR/2: alta %d dias, baixa %d dias",dirUp,dirDn));
      Print("  Condicionais de sequencia (rompimento = fechamento alem da linha):");
      Print(StringFormat("  Ganhou OR15 max: %d dias -> depois PDH %d (%.1f%%) | ADR/2 topo %d (%.1f%%)",
         or15Up,or15UpPdh,or15Up>0?100.0*or15UpPdh/or15Up:0,or15UpAdr,or15Up>0?100.0*or15UpAdr/or15Up:0));
      Print(StringFormat("  Perdeu OR15 min: %d dias -> depois PDL %d (%.1f%%) | ADR/2 fundo %d (%.1f%%)",
         or15Dn,or15DnPdl,or15Dn>0?100.0*or15DnPdl/or15Dn:0,or15DnAdr,or15Dn>0?100.0*or15DnAdr/or15Dn:0));
      Print(StringFormat("  Ganhou PDH: %d dias -> depois ADR/2 topo %d (%.1f%%)",
         pdhBreak,pdhAdr,pdhBreak>0?100.0*pdhAdr/pdhBreak:0));
      Print(StringFormat("  Perdeu PDL: %d dias -> depois ADR/2 fundo %d (%.1f%%)",
         pdlBreak,pdlAdr,pdlBreak>0?100.0*pdlAdr/pdlBreak:0));
      Print("  Somente com alvo ainda a frente no fechamento do rompimento:");
      Print(StringFormat("  OR15 max -> PDH a frente: %d dias, chegou %d (%.1f%%) | ADR/2 topo a frente: %d, chegou %d (%.1f%%)",
         orUpPdhAhead,orUpPdhHit,orUpPdhAhead>0?100.0*orUpPdhHit/orUpPdhAhead:0,
         orUpAdrAhead,orUpAdrHit,orUpAdrAhead>0?100.0*orUpAdrHit/orUpAdrAhead:0));
      Print(StringFormat("  OR15 min -> PDL a frente: %d dias, chegou %d (%.1f%%) | ADR/2 fundo a frente: %d, chegou %d (%.1f%%)",
         orDnPdlAhead,orDnPdlHit,orDnPdlAhead>0?100.0*orDnPdlHit/orDnPdlAhead:0,
         orDnAdrAhead,orDnAdrHit,orDnAdrAhead>0?100.0*orDnAdrHit/orDnAdrAhead:0));
      Print(StringFormat("  PDH -> ADR/2 topo a frente: %d dias, chegou %d (%.1f%%) | PDL -> ADR/2 fundo a frente: %d, chegou %d (%.1f%%)",
         pdhAdrAhead,pdhAdrHit,pdhAdrAhead>0?100.0*pdhAdrHit/pdhAdrAhead:0,
         pdlAdrAhead,pdlAdrHit,pdlAdrAhead>0?100.0*pdlAdrHit/pdlAdrAhead:0));
      PrintOrbComparison(daily,nd,openMin);
      Print("  Nota: primeiro toque medio e o minuto de abertura da barra do timeframe; destino no mesmo candle do rompimento nao conta (sequencia intrabar desconhecida).");
   }
   static ulong lastDraw=0;
   if(rates_total!=prev_calculated || GetTickCount64()-lastDraw>=(ulong)MathMax(0,InpRefreshMs))
   { Panel(); LineNames(); lastDraw=GetTickCount64(); }
   return rates_total;
}
