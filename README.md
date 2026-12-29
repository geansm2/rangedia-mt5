# RangeDia — Movimento Restante (MT5)

Indicador para MetaTrader 5 que desenha os níveis do dia a partir da abertura da sessão: máxima/mínima do dia anterior (PDH/PDL), opening range de 15 e 30 minutos (OR15/OR30), e as bandas de ADR/2 e ADR cheio acima e abaixo da abertura. Um painel mostra ADR, range já consumido, sigma aproximado e quanto falta para as bandas.

Serve para qualquer ativo com sessão diária definida (índice, dólar, ações); foi desenvolvido e usado no mini índice (WIN/WINFUT) com abertura às 09:00.

## Instalação

1. Copie `RangeDia_MovimentoRestante_WIN.mq5` para `MQL5/Indicators` do seu terminal.
2. Compile no MetaEditor (F7) ou reinicie o terminal.
3. Arraste o indicador para o gráfico.

## Inputs

| Input | Padrão | Significado |
|---|---|---|
| `InpAdrDays` | 14 | Dias do ADR (exclui o dia corrente) |
| `InpOpenHour` / `InpOpenMin` | 9 / 0 | Abertura da sessão |
| `InpShowLineNames` | true | Nome de cada linha à direita do gráfico |
| `InpLabelOffsetBars` | 3 | Barras à direita do último candle para as legendas |
| `InpPrintStats` | false | Estatística histórica no Experts (trava alguns segundos ao carregar) |
| `InpRefreshMs` | 500 | Intervalo mínimo de redesenho do painel/legendas |
| `InpMaxBars` | 10000 | Teto de histórico calculado, alinhado ao início do dia |

## Como ler

- **PDH/PDL**: máxima e mínima do dia anterior.
- **OR15/OR30**: máxima e mínima dos primeiros 15/30 minutos, sempre calculados das barras M15, independente do timeframe do gráfico. Quando os dois níveis coincidem, a legenda vira `OR15/OR30`.
- **ADR/2 topo/fundo**: abertura ± ADR/2, onde ADR é a média do range diário dos últimos `InpAdrDays` dias fechados.
- **ADR cheio topo/fundo**: abertura ± ADR.
- **Painel**: ADR em pontos, range do dia e percentual do ADR consumido, sigma aproximado (ADR/1.596, aproximação de range esperado normal — não é o sigma de um indicador StdDev), e distância restante até as bandas ADR/2.

## Estatística no Experts (opcional)

Com `InpPrintStats=true`, ao carregar o indicador imprime no Experts, sobre os dias históricos calculados:

- frequência de toque de cada nível e minuto médio do primeiro toque;
- condicionais de sequência: rompimento (fechamento além da linha) de OR15/PDH/PDL e chegada posterior ao próximo nível, incluindo o subconjunto em que o alvo ainda estava à frente no fechamento do rompimento;
- comparativo ORB 5/15/30/60 em barras M5: primeiro rompimento do dia, tamanho do range, distância ao alvo ADR/2, corrida alvo × stop (extremo oposto e ponto médio) e MFE/MAE médios.

Frequência de chegada não é expectancy: sem distância ao alvo versus stop, custos e regra de saída, os percentuais descrevem o passado, não prometem resultado.

## Notas de cálculo

- PDH/PDL e ADR usam somente dias fechados anteriores ao dia da barra; cada dia histórico usa os seus próprios níveis.
- A OR do dia corrente atualiza ao fechar cada barra M15 dos primeiros 30 minutos.
- O cálculo é incremental: a cada tick só o dia corrente é recalculado; o D1 é copiado uma vez por dia.

## Licença

MIT. Uso, cópia, modificação e redistribuição permitidos, mantendo o aviso de copyright. O software é fornecido sem garantia. Código aberto educacional, não é recomendação de investimento.
