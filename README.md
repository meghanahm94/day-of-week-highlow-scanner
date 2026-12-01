# Day-of-Week High/Low Scanner

A Python tool that pulls daily price data from MetaTrader 5, checks 37 instruments against a day-of-week pattern, and emails the matching symbols with their price targets.

Built on Tom Hougaard's day-of-week high/low idea. I tested the pattern on three and a half years of data before automating it.

## The pattern

| Setup | Condition (same week) | Expectation | Target |
|---|---|---|---|
| Friday → Monday | Friday's high is below Thursday's high | Monday trades down to Friday's low | Friday's low |
| Wednesday → Thursday | Wednesday's high is below Monday's high | Thursday trades down to Wednesday's low | Wednesday's low |

## Step 1: test before building

I first wrote the logic as an MT4 script and back-tested it on daily data from **January 2022 to August 2025**, across forex pairs, metals, oil, US indices and crypto.

| | Setups | Target reached | Hit rate |
|---|---|---|---|
| Friday → Monday | 3,750 | 2,901 | **77.4%** |
| Wednesday → Thursday | 3,323 | 2,384 | **71.7%** |
| Both | 7,073 | 5,285 | **74.7%** |

Per-symbol hit rates are in [`results/hit_rates_by_symbol.csv`](results/hit_rates_by_symbol.csv). The range is 59% (GBP/NZD, Wednesday → Thursday) to 89% (NZD/CHF, Friday → Monday). Friday → Monday was the stronger setup for most symbols.

**How to read these numbers:** the hit rate measures how often the target price was reached on the next session. It is not a profit figure. There is no stop-loss in the test, and spread and entry timing are not modelled, so a trading rule built on this still needs its own back-test.

## Step 2: automate it

`scanner.py`, run on a Saturday, Sunday, Monday or Thursday:

1. **Connects to MT5** with retry logic, and checks that each symbol has enough daily bars before using it.
2. **Checks the setup that applies to today**: Friday → Monday at the weekend and on Monday, Wednesday → Thursday on Thursday.
3. **Builds an HTML email** listing every matching symbol and its target.
4. **Sends it over SMTP** to a recipient list.

Sample email (recipient addresses removed):

<img src="images/sample_alert_email.png" width="420" alt="Sample alert email">

`MonThursStrategyEA.mq4` is a companion MT4 Expert Advisor for the same pattern. It runs the same checks inside the terminal and sends push or sound alerts, with optional order placement (off by default), risk-based lot sizing and a daily trade limit.

## Setup

```bash
pip install MetaTrader5 pandas
cp config.example.json config.json   # then fill in your Gmail address, an app password and recipients
python scanner.py
```

The MT5 terminal must be open and logged in. `config.json` holds credentials and is excluded from the repository through `.gitignore`.

## Tools

Python (MetaTrader5 API, pandas, smtplib, HTML email), MQL4, Excel for the hit-rate analysis.

---
Meghana Holemadlu Murthy · [LinkedIn](https://www.linkedin.com/in/meghanahm/)
