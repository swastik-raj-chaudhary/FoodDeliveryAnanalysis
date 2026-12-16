# Power BI Dashboard Build Guide: Food Delivery Performance Dashboard

> **Platform Note (macOS vs. Windows):**  
> Microsoft Power BI Desktop is a Windows-only application and `.pbix` is a proprietary binary package. To create and save `powerbi/food_delivery_dashboard.pbix` connected to Oracle Database, open Power BI Desktop on a Windows PC or Windows VM (e.g., Parallels / UTM / Azure VM) and follow this exact specification.

---

## 1. Data Connection & Model Setup
1. Open **Power BI Desktop** → **Get Data** → **Oracle database**.
2. Enter your Oracle Server (`<host>:1521/<service_name>` or TNS alias) and choose **Import** (or DirectQuery).
3. Load the views from [`sql/04_create_views.sql`](../sql/04_create_views.sql) (or paste the queries from [`Power_Query_Oracle_M.pq`](Power_Query_Oracle_M.pq)):
   - `VW_DELIVERY_ANALYSIS` (Primary Fact View)
   - `VW_RESTAURANT_PERFORMANCE`
   - `VW_RATING_ANALYSIS`
   - `VW_TOP_RESTAURANTS`
   - `VW_MONTHLY_ORDER_TRENDS`
   - `DimDate` (M Date dimension linked to `VW_DELIVERY_ANALYSIS[ORDER_DATE]`, Many-to-One, Single direction).
4. Create a dedicated `_Measures` table (**Enter Data** → blank table `_Measures`) and paste all measures from [`DAX_Measures.dax`](DAX_Measures.dax).

---

## 2. Global Interactive Slicers (Synced Across All 4 Pages)
Place a clean top/left slicer bar and sync via **View → Sync Slicers**:
- **Outlet / Brand Slicer:** `VW_DELIVERY_ANALYSIS[RESTAURANT_NAME]` → `VW_DELIVERY_ANALYSIS[OUTLET_LABEL]` (hierarchical slicer)
- **Date Slicer:** `DimDate[Date]` (Between slider) & `DimDate[YearMonth]`
- **Location / Subzone Slicer:** `VW_DELIVERY_ANALYSIS[ORDER_SUBZONE]`
- **Order Status Slicer:** `VW_DELIVERY_ANALYSIS[ORDER_STATUS]`

---

## 3. Page-by-Page Layout

### Page 1: Executive Overview
- **Top KPI Cards (5):**
  1. `Total Orders` (`21,321`)
  2. `Total Restaurants` (`21` outlets / `6` brands)
  3. `Average Delivery / Fulfillment Time (min)` (`22.15 min`)
  4. `Average Customer Rating` (`4.36`)
  5. `Delayed Orders Percentage` (`15.93%`)
- **Visuals:**
  - **Bar Chart:** `Total Orders` by `OUTLET_LABEL`
  - **Bar Chart:** `Average Delivery / Fulfillment Time (min)` by `OUTLET_LABEL` (with constant SLA line at `30 min`)
  - **Clustered Column Chart:** `Average Customer Rating` by `RESTAURANT_NAME`
  - **Line & Clustered Column Chart:** `Total Orders` and `Delayed Orders Percentage` by `DimDate[MonthName]` (with drill-down to `Date`)

### Page 2: Restaurant Performance
- **Visuals:**
  - **Matrix / Table (Top 10 Outlets):** `OUTLET_LABEL`, `Restaurant Rank`, `Total Orders`, `Total Revenue (INR)`, `Average Delivery / Fulfillment Time (min)`, `Average Customer Rating`, `Delayed Orders Percentage` (Filter visual by `Top 10 Restaurant Flag = "Top 10"`).
  - **Scatter Chart (Performance Matrix):** X = `Average Delivery / Fulfillment Time (min)`, Y = `Average Customer Rating`, Size = `Total Orders`, Details = `OUTLET_LABEL`.
  - **Cards / Callouts:** Best Performing Outlet vs. Highest-Delay Outlet.

### Page 3: Delivery Efficiency
- **Visuals:**
  - **Histogram / Column Chart:** Order count binned by `FULFILLMENT_DURATION_MIN` (2-min bins) with `30 min` SLA and `42.17 min` IQR outlier reference lines.
  - **Tornado / Ranked Bar Chart:** Fastest vs. Slowest Outlets (`Average KPT (min)` + `Average Rider Wait (min)` stacked).
  - **Stacked Column Chart (Root Cause):** `Order Ready Marked` (`Correctly`, `Incorrectly`, `Missed`) vs. `Average Rider Wait (min)` and `Delayed Orders Percentage`.
  - **Line Chart:** Hourly order volume & `Delayed Orders Percentage` by `ORDER_HOUR`.
  - **Detail Table:** Filtered to `IS_FULFILLMENT_OUTLIER = 1` (`781` extreme fulfillment records).

### Page 4: Customer Ratings
- **KPI Cards:** `Average Customer Rating` (`4.36`), `Rated Orders` (`2,491`), `Rating Coverage Percentage` (`11.68%`), `Low Rated Orders (1-2 Stars)` (`259`).
- **Visuals:**
  - **Column Chart:** Order count by `RATING` (`1` through `5`, excluding `BLANK()`).
  - **Bar Chart:** `Average Customer Rating` by `OUTLET_LABEL` (filter `Rated Orders >= 5` to prevent small-sample distortion).
  - **Bar Chart:** `Total Orders` by `COMPLAINT_TAG` (excluding blank).
  - **Scatter / Comparison Chart:** `Average Delivery / Fulfillment Time (min)` vs. `Average Customer Rating` across outlets and across `IS_DELAYED_ORDER`.

---

## 4. Export & Publish
- Save the completed file as `powerbi/food_delivery_dashboard.pbix`.
- Capture full-page screenshots (`screenshots/dashboard_preview.png` and page captures) to include in `README.md`.
