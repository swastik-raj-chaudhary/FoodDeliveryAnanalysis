# Food Delivery Analysis — End-to-End Data Analytics Portfolio Project

A complete, production-structured data analytics solution analyzing **21,321 food delivery orders** across **21 restaurant outlets (6 brands)** and **11,607 unique customers** in **Delhi NCR** (`2024-09-01` to `2025-01-31`).

---

## Business Problem & Objectives
Food delivery platforms and cloud-kitchen groups lose revenue and customer trust when kitchen bottlenecks and inaccurate dispatch workflows cause riders to wait unnecessarily. This project builds an end-to-end analytics pipeline to answer:
1. Which are the **top 10 performing restaurant outlets** by volume, revenue, speed, and rating?
2. What are the **fastest and slowest outlets**, and how many orders breach the **30-minute pre-dispatch fulfillment SLA**?
3. What **operational root causes** drive delays and unusually long fulfillment times?
4. How are **customer ratings** and **complaints** distributed, and how do we handle missing ratings without statistical distortion?

---

## Technology Stack
- **Python 3.14:** `pandas`, `numpy`, `matplotlib`, `seaborn`, `jupyter`, `python-oracledb`, `python-dotenv`, `reportlab`
- **Database:** Oracle SQL (3NF schema, constraints, indexes, CTEs, window functions, Power BI views)
- **Business Intelligence:** Power BI Desktop specification (Power Query M for Oracle, DAX measures, 4-page interactive dashboard guide)
- **Tooling:** VS Code, Git, Markdown, PDF automated reporting

---

## Dataset Source & Scope Notes
- **Source:** [Kaggle — Food Delivery Order History Data](https://www.kaggle.com/datasets/sujalsuthar/food-delivery-order-history-data)
- **Dimensions:** `21,321` rows × `29` raw columns
- **Scope & Limitations (Documented Transparently):**
  - **Fulfillment Time Definition:** The raw CSV tracks **Kitchen Preparation Time (`KPT duration (minutes)`)** and **Rider Wait Time (`Rider wait time (minutes)`)** plus `Distance` (`<1km` to `21km`), without a separate road-transit duration column. Efficiency is therefore analyzed using **Pre-Dispatch Fulfillment Time (`KPT + Rider Wait`)**.
  - **Restaurant Hierarchy:** There are `21` unique `Restaurant ID` outlets across `6` brand names (`Aura Pizzas`, `Swaad`, `Dilli Burger Adda`, `Tandoori Junction`, `The Chicken Junction`, `Masala Junction`).
  - **No Driver IDs:** Because the source dataset lacks `Delivery Partner ID`, no `DELIVERY_PARTNERS` table is fabricated.

---

## Architecture

```text
dataset/raw_data.csv (21,321 rows)
        │
        ▼  python/clean_data.py + notebooks/02_data_cleaning.ipynb
dataset/cleaned_data.csv + rejected_records.csv + data_quality_report.csv
        │
        ├──► notebooks/03_exploratory_data_analysis.ipynb ──► screenshots/*.png & reports/*.pdf
        │
        ▼  python/load_to_oracle.py (python-oracledb)
Oracle Database (RESTAURANTS, CUSTOMERS, ORDERS, RATINGS)
        │
        ▼  sql/03_analysis_queries.sql & sql/04_create_views.sql (VW_*)
Power BI Desktop (powerbi/Power_Query_Oracle_M.pq + DAX_Measures.dax)
```

---

## Repository Structure

```text
Food-Delivery-Analysis/
├── dataset/
│   ├── raw_data.csv
│   ├── cleaned_data.csv
│   ├── rejected_records.csv
│   └── data_quality_report.csv
├── notebooks/
│   ├── 01_data_understanding.ipynb
│   ├── 02_data_cleaning.ipynb
│   └── 03_exploratory_data_analysis.ipynb
├── python/
│   ├── config.py
│   ├── clean_data.py
│   ├── load_to_oracle.py
│   └── generate_reports.py
├── sql/
│   ├── 01_create_tables.sql
│   ├── 02_load_data.sql
│   ├── 03_analysis_queries.sql
│   ├── 04_create_views.sql
│   └── 05_validation_queries.sql
├── powerbi/
│   ├── DAX_Measures.dax
│   ├── Power_Query_Oracle_M.pq
│   └── PowerBI_Dashboard_Build_Guide.md
├── reports/
│   ├── data_quality_report.pdf
│   ├── business_insights.pdf
│   └── dashboard_demo_video_plan.md
├── screenshots/
│   ├── 01_top10_outlets_and_speed.png
│   ├── 02_fulfillment_distribution_boxplot.png
│   ├── 03_rating_distribution_and_brand_comparison.png
│   ├── 04_delay_causes_ready_mark_and_hourly.png
│   └── 05_monthly_trends_and_correlation.png
├── .env.example
├── .gitignore
├── requirements.txt
└── README.md
```

---

## Setup & Execution (macOS)

### 1. Python Environment
```bash
cd /Users/tejbahadur/.gemini/antigravity/scratch/Food-Delivery-Analysis
python3 -m venv .venv
source .venv/bin/activate
pip install --upgrade pip
pip install -r requirements.txt
```

### 2. Run Data Cleaning & PDF Reports
```bash
python python/clean_data.py
python python/generate_reports.py
```

### 3. Oracle Database Setup & Loading
Configure `.env` from `.env.example` (supports **Oracle Autonomous Database Always Free Cloud** or a local **Docker/Colima Oracle Free** container via `python-oracledb` Thin mode—no Instant Client needed):
```bash
cp .env.example .env
# Edit .env with ORACLE_USER, ORACLE_PASSWORD, ORACLE_DSN
```
1. Execute [`sql/01_create_tables.sql`](sql/01_create_tables.sql) in SQL Developer / SQLcl.
2. Validate payload preparation locally, then load into Oracle:
   ```bash
   python python/load_to_oracle.py --dry-run
   python python/load_to_oracle.py
   ```
3. Execute [`sql/04_create_views.sql`](sql/04_create_views.sql), [`sql/03_analysis_queries.sql`](sql/03_analysis_queries.sql), and [`sql/05_validation_queries.sql`](sql/05_validation_queries.sql).

### 4. Power BI Desktop (Windows / VM)
Power BI Desktop runs on Windows. Open Power BI Desktop on a Windows PC or VM and follow [`powerbi/PowerBI_Dashboard_Build_Guide.md`](powerbi/PowerBI_Dashboard_Build_Guide.md) using [`powerbi/Power_Query_Oracle_M.pq`](powerbi/Power_Query_Oracle_M.pq) and [`powerbi/DAX_Measures.dax`](powerbi/DAX_Measures.dax) to generate `powerbi/food_delivery_dashboard.pbix`.

---

## Key Verified Business Insights
- **Order Scale & Revenue:** `21,321` orders (`₹14,554,058.14` total value), `21,131` delivered, `158` rejected. Top 2 outlets (`Aura Pizzas - Sector 4` with `4,614` orders and `Aura Pizzas - GK2` with `4,418` orders) generate **42.4%** of total volume.
- **Fulfillment Speed & SLA:** Average pre-dispatch fulfillment is **`22.15 min`** (`17.33 min` KPT + `4.83 min` rider wait). **`3,340` orders (`15.93%` of `20,963` timed orders)** exceed the 30-minute SLA, and **`781` statistical outliers** exceed the `42.17 min` IQR upper fence.
- **#1 Operational Delay Driver:** Marking *Order Ready* **`Incorrectly`** (`1,895` orders) nearly **doubles** rider wait time from **`4.44 min`** to **`8.63 min`** and raises SLA delays from **`14.75%`** to **`27.67%`**.
- **Customer Ratings:** Average rating is **`4.36 / 5.00`** across **`2,491` rated orders** (`18,830` unrated orders preserved as `NULL`), with `259` 1–2 star reviews led by taste/quality (`120` complaints) and packaging/spillage (`104` complaints).
- **Monthly Trend:** Volume peaked in **November 2024 (`4,491` orders)**; December 2024 hit peak revenue (`₹3,090,128.91`) and delay rate (`17.64%`); January 2025 improved delays down to **`13.03%`**.

---

## EDA Visual Highlights
![Top 10 Outlets & Fulfillment Speed](screenshots/01_top10_outlets_and_speed.png)
![Delay Causes & Hourly Demand](screenshots/04_delay_causes_ready_mark_and_hourly.png)
![Monthly Trends & Correlation Heatmap](screenshots/05_monthly_trends_and_correlation.png)

---

## Challenges Faced & Future Improvements
- **Challenges:** Handling `88.32%` sparse ratings without biased mean imputation, identifying an invalid `0.0 min` KPT placeholder (`Order Ready Marked = Missed`), distinguishing `2` legitimate same-minute repeat orders from duplicates, and normalizing `3` Restaurant IDs spanning `Sector 135` and `Shahdara`.
- **Future Improvements:** Add post-pickup GPS transit timestamps to capture end-to-end door-to-door delivery times, integrate weather/traffic APIs, and build a KPT prediction model to dynamically buffer rider dispatch.
