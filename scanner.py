import MetaTrader5 as mt5
import pandas as pd
import datetime
import json
import smtplib
import time
from email.mime.multipart import MIMEMultipart
from email.mime.text import MIMEText

# ---------- LOAD CONFIG ----------
with open("config.json", "r") as f:
    config = json.load(f)

EMAIL_SENDER = config['email_sender']
EMAIL_PASSWORD = config['email_password']
EMAIL_RECEIVERS = config['email_receivers']
SYMBOLS = config['symbols']
SMTP_SERVER = config['smtp_server']
SMTP_PORT = config['smtp_port']
DAYS_LOOKBACK = 7

# ---------- INITIALIZE MT5 WITH RETRY LOGIC ----------
def initialize_mt5_with_retry(max_retries=5, delay_seconds=3):
    """Initialize MT5 with retry logic and complete data verification"""
    for attempt in range(max_retries):
        print(f"🔄 Attempting to initialize MT5 (attempt {attempt + 1}/{max_retries})...")
        
        if mt5.initialize():
            print("✅ MT5 initialized successfully")
            
            # Wait for data to sync
            print("⏳ Waiting for market data to synchronize...")
            time.sleep(delay_seconds)
            
            # Verify we can get COMPLETE data for ALL symbols
            print("🔍 Verifying data availability for all symbols...")
            symbols_with_data = 0
            total_symbols = len(SYMBOLS)
            
            for symbol in SYMBOLS:
                try:
                    # Check if we can get at least 7 days of data
                    test_data = mt5.copy_rates_from_pos(symbol, mt5.TIMEFRAME_D1, 0, 7)
                    if test_data is not None and len(test_data) >= 7:
                        symbols_with_data += 1
                        print(f"✅ {symbol}: {len(test_data)} days available")
                    else:
                        print(f"⚠️ {symbol}: insufficient data ({len(test_data) if test_data else 0} days)")
                except Exception as e:
                    print(f"❌ {symbol}: error checking data - {e}")
            
            # Require at least 90% of symbols to have complete data
            data_completion_rate = symbols_with_data / total_symbols
            print(f"   Data completion: {symbols_with_data}/{total_symbols} symbols ({data_completion_rate:.1%})")
            
            if data_completion_rate >= 0.9:  # 90% threshold
                print("✅ Market data fully synchronized and ready")
                return True
            else:
                print(f"⚠️ Data not fully ready yet ({data_completion_rate:.1%}), retrying in {delay_seconds} seconds...")
                mt5.shutdown()
                time.sleep(delay_seconds)
        else:
            print(f"❌ MT5 initialization failed (attempt {attempt + 1})")
            if attempt < max_retries - 1:
                time.sleep(delay_seconds)
    
    print("❌ Failed to initialize MT5 with complete data after all retries")
    return False

# Initialize MT5
if not initialize_mt5_with_retry():
    print("❌ Unable to initialize MT5. Exiting...")
    quit()

def get_daily_data(symbol, days=7):
    """Get daily data with validation"""
    try:
        utc_to = datetime.datetime.utcnow()
        utc_from = utc_to - datetime.timedelta(days=days)
        rates = mt5.copy_rates_range(symbol, mt5.TIMEFRAME_D1, utc_from, utc_to)
        
        if rates is None or len(rates) == 0:
            print(f"⚠️ No data received for {symbol}")
            return pd.DataFrame()
        
        df = pd.DataFrame(rates)
        if len(df) < 5:
            print(f"⚠️ Insufficient data for {symbol}: only {len(df)} days available")
            return pd.DataFrame()
            
        return df
    except Exception as e:
        print(f"❌ Error getting data for {symbol}: {e}")
        return pd.DataFrame()

def analyze_symbols():
    today = datetime.datetime.now().strftime('%A')
    results = []
    email_subject = ""
    heading = ""
    date_line = ""
    
    print(f"📅 Running analysis for {today}")

    if today in ['Saturday', 'Sunday', 'Monday']:
        # Friday-Monday logic
        print("   Analyzing Friday-Monday reversal patterns...")
        email_subject = "   Trading Alerts for Monday"
        heading = "📊 TRADING ALERTS ‼️ "

        monday_date = None
        symbols_analyzed = 0
        symbols_with_data = 0

        for symbol in SYMBOLS:
            symbols_analyzed += 1
            df = get_daily_data(symbol, DAYS_LOOKBACK)
            
            if len(df) >= 5:
                symbols_with_data += 1
                df['time'] = pd.to_datetime(df['time'], unit='s')
                df['weekday'] = df['time'].dt.day_name()

                thursday = df[df['weekday'] == 'Thursday']
                friday = df[df['weekday'] == 'Friday']
                
                if not thursday.empty and not friday.empty:
                    if friday.iloc[-1]['high'] < thursday.iloc[-1]['high']:
                        if monday_date is None:
                            mdt = friday.iloc[-1]['time'] + pd.Timedelta(days=3)
                            monday_date = f"{mdt.strftime('%B')}, {mdt.day}, {mdt.year}"
                        results.append({
                            "symbol": symbol,
                            "comp_high_1": friday.iloc[-1]['high'],
                            "comp_high_2": thursday.iloc[-1]['high'],
                            "target": friday.iloc[-1]['low'],
                            "label1": "Friday High",
                            "label2": "Thursday High"
                        })
                        print(f"✅ Pattern found for {symbol}")

        if monday_date is None:
            monday_date = "N/A"
        date_line = f"📆 {monday_date} | {len(results)} Symbols Found"
        
        print(f"   Analysis complete: {symbols_analyzed} symbols analyzed, {symbols_with_data} had sufficient data, {len(results)} patterns found")

    elif today == 'Thursday':
        # Wednesday-Thursday logic
        print("   Analyzing Monday-Wednesday reversal patterns...")
        email_subject = "   Trading Alerts for Thursday"
        heading = "   TRADING ALERTS ‼️  "

        thursday_date = None
        symbols_analyzed = 0
        symbols_with_data = 0

        for symbol in SYMBOLS:
            symbols_analyzed += 1
            df = get_daily_data(symbol, DAYS_LOOKBACK)
            
            if len(df) >= 5:
                symbols_with_data += 1
                df['time'] = pd.to_datetime(df['time'], unit='s')
                df['weekday'] = df['time'].dt.day_name()

                monday = df[df['weekday'] == 'Monday']
                wednesday = df[df['weekday'] == 'Wednesday']
                
                if not monday.empty and not wednesday.empty:
                    if wednesday.iloc[-1]['high'] < monday.iloc[-1]['high']:
                        if thursday_date is None:
                            tdt = wednesday.iloc[-1]['time'] + pd.Timedelta(days=1)
                            thursday_date = f"{tdt.strftime('%B')}, {tdt.day}, {tdt.year}"
                        results.append({
                            "symbol": symbol,
                            "comp_high_1": wednesday.iloc[-1]['high'],
                            "comp_high_2": monday.iloc[-1]['high'],
                            "target": wednesday.iloc[-1]['low'],
                            "label1": "Wednesday High",
                            "label2": "Monday High"
                        })
                        print(f"✅ Pattern found for {symbol}")

        if thursday_date is None:
            thursday_date = "N/A"
        date_line = f"📆 {thursday_date} | {len(results)} Symbols Found"
        
        print(f"   Analysis complete: {symbols_analyzed} symbols analyzed, {symbols_with_data} had sufficient data, {len(results)} patterns found")

    else:
        # Tuesday, Wednesday, Friday - no analysis needed
        print(f"ℹ️ No analysis needed for {today}")
        print("📧 No email will be sent on this day")
        return None, None, None, None

    return results, email_subject, heading, date_line

def generate_html(result_list, heading, date_line):
    if not result_list:
        return "<h3>No matching symbols found.</h3>"

    html = f"<h2>{heading}</h2>"
    html += f"<p>{date_line}</p><br>"

    for item in result_list:
        # Use full precision, fallback to 5 decimal places if formatting issues
        try:
            target_str = str(item['target'])
        except Exception:
            target_str = f"{item['target']:.5f}"

        html += (
            f"📈 <b>{item['symbol']}</b><br>"
            f"🎯 <b>TARGET:</b> {target_str}<br><br>"
        )

    # Footer and disclaimer
    html += (
        "<br><hr>"
        "<p><b>Prepared by:</b> Meghana Holemadlu Murthy</p>"
        "<p style='color:red;'><b>⚠️DISCLAIMER:</b> This analysis is for educational purposes only "
        "and does not constitute financial advice. Trade at your own risk.</p>"
    )

    return html

def send_email(subject, body):
    msg = MIMEMultipart()
    msg['From'] = EMAIL_SENDER
    msg['To'] = ', '.join(EMAIL_RECEIVERS)
    msg['Subject'] = subject
    msg.attach(MIMEText(body, 'html'))

    try:
        server = smtplib.SMTP(SMTP_SERVER, SMTP_PORT)
        server.starttls()
        server.login(EMAIL_SENDER, EMAIL_PASSWORD)
        server.sendmail(EMAIL_SENDER, EMAIL_RECEIVERS, msg.as_string())
        server.quit()
        print("✅ Email sent successfully.")
    except Exception as e:
        print(f"❌ Failed to send email: {e}")

# ---------- MAIN ----------
if __name__ == "__main__":
    try:
        print("🚀 Starting Trading Alert Analysis...")
        print("=" * 50)
        
        # Pre-load data for all symbols to ensure synchronization
        print("🔄 Pre-loading data for all symbols...")
        for symbol in SYMBOLS:
            try:
                # Force data load for each symbol
                test_data = mt5.copy_rates_from_pos(symbol, mt5.TIMEFRAME_D1, 0, 7)
                if test_data is not None and len(test_data) >= 7:
                    print(f"✅ {symbol}: {len(test_data)} days loaded")
                else:
                    print(f"⚠️ {symbol}: {len(test_data) if test_data else 0} days available")
            except Exception as e:
                print(f"❌ {symbol}: error - {e}")
        
        print("=" * 30)
        
        results, subject, heading, date_line = analyze_symbols()
        
        # Only send email if analysis was performed and results exist
        if results is not None:
            if results:
                print(f"📧 Preparing email with {len(results)} trading opportunities...")
                html_body = generate_html(results, heading, date_line)
                send_email(subject, html_body)
            else:
                print("📧 No trading patterns found, sending 'no results' email...")
                html_body = generate_html(results, heading, date_line)
                send_email(subject, html_body)
        else:
            print("📧 No email sent - not a trading analysis day")
        
        print("=" * 50)
        print("🏁 Analysis complete!")
        
    except Exception as e:
        print(f"❌ Unexpected error: {e}")
    finally:
        mt5.shutdown()
        print("🔌 MT5 connection closed")


