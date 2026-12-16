# Dashboard Demo Video Plan (2–3 Minutes)

**Target Audience:** Hiring Managers, Analytics Team Leads, and Data Science / BI Interviewers  
**Format:** Screen Recording (1080p) with Voiceover  

---

## Segment 1: Hook & Business Context (0:00 – 0:25)
- **Visual:** Show architecture diagram from `README.md` (`Raw CSV -> Python Cleaning -> Oracle SQL Views -> Power BI Dashboard`).
- **Narration:** Introduce the *Food Delivery Analysis* project covering `21,321` real-world orders across `21` restaurant outlets (`6` brands) and `11,607` customers in Delhi NCR (`Sep 2024 – Jan 2025`). State the business goal: uncover revenue concentration, delivery/fulfillment bottlenecks, and rating drivers.

## Segment 2: Data Engineering & Quality Highlights (0:25 – 0:55)
- **Visual:** Briefly flash `python/clean_data.py`, `dataset/data_quality_report.csv`, and `sql/04_create_views.sql`.
- **Narration:** Highlight real-world data integrity decisions—preserving `88.32%` unrated orders as `NULL` rather than imputing averages, nullifying an invalid `0.0 min` KPT placeholder, retaining `781` IQR statistical outliers (`> 42.17 min`) for investigation, preserving `2` legitimate same-minute repeat orders, and loading into a 3NF Oracle schema (`RESTAURANTS`, `CUSTOMERS`, `ORDERS`, `RATINGS`).

## Segment 3: Page 1 — Executive Overview (0:55 – 1:25)
- **Visual:** Power BI **Executive Overview** page. Hover over KPI cards (`21,321` orders, `21` outlets, `22.15 min` avg fulfillment, `4.36` avg rating, `15.93%` SLA delay rate). Click a month on the trend chart to demonstrate cross-filtering.
- **Narration:** Call out peak volume in November 2024 (`4,491` orders), peak revenue in December 2024 (`₹30.90L`), and the operational turnaround in January 2025 (`12.97%` delay rate).

## Segment 4: Page 2 — Restaurant Performance (1:25 – 1:55)
- **Visual:** Switch to **Restaurant Performance**. Show Top 10 outlets ranked via DAX `RANKX`, then click `Aura Pizzas - Sector 4` and `Aura Pizzas - DLF Phase 1`.
- **Narration:** Explain how the top two outlets (`Aura Pizzas - Sector 4` and `GK2`) drive `42.4%` of all orders, while `Aura Pizzas - DLF Phase 1` (`24.72 min`, `20.94%` delayed) lags high-volume peers.

## Segment 5: Page 3 & 4 — Delivery Bottlenecks & Customer Ratings (1:55 – 2:35)
- **Visual:** Switch to **Delivery Efficiency**, filter `Order Ready Marked = Incorrectly`, then switch to **Customer Ratings** and filter `Complaint Tag`.
- **Narration:** Reveal the #1 actionable operational finding: marking *Order Ready* incorrectly nearly **doubles** rider wait time (`4.44 min` → `8.63 min`) and raises the SLA delay rate from `14.84%` to `27.84%`. Close by showing `177` 1-star ratings and top complaint tags (`Poor taste or quality`, `Poor packaging or spillage`).

## Segment 6: Closing & Recommendations (2:35 – 2:50)
- **Visual:** Show `reports/business_insights.pdf` summary slide / recommendations.
- **Narration:** Summarize recommendations (kitchen ready-mark automation, prep buffering for multi-item orders, DLF Phase 1 & Tandoori Junction process audits) and invite viewers to explore the GitHub repository.
