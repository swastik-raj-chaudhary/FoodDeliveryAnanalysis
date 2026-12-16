// ============================================================================
// Power_Query_Oracle_M.pq
// Power Query (M) Scripts to Connect Power BI Desktop to Oracle Views
// Replace <ORACLE_HOST>:<PORT>/<SERVICE_NAME> and <SCHEMA_USER> with yours.
// ============================================================================

// --- Query 1: Fact Orders (VW_DELIVERY_ANALYSIS) ---
let
    Source = Oracle.Database("<ORACLE_HOST>:1521/<SERVICE_NAME>", [HierarchicalNavigation = true]),
    Schema = Source{[Schema = "<SCHEMA_USER>"]}[Data],
    VW_DELIVERY_ANALYSIS = Schema{[Name = "VW_DELIVERY_ANALYSIS"]}[Data],
    ChangedTypes = Table.TransformColumnTypes(
        VW_DELIVERY_ANALYSIS,
        {
            {"ORDER_ID", Int64.Type},
            {"RESTAURANT_ID", Int64.Type},
            {"ORDER_PLACED_AT", type datetime},
            {"ORDER_DATE", type date},
            {"ORDER_HOUR", Int64.Type},
            {"DISTANCE_KM", type number},
            {"ITEM_COUNT", Int64.Type},
            {"TOTAL_AMOUNT", type number},
            {"TOTAL_DISCOUNT", type number},
            {"KPT_DURATION_MIN", type number},
            {"RIDER_WAIT_TIME_MIN", type number},
            {"FULFILLMENT_DURATION_MIN", type number},
            {"IS_KPT_OUTLIER", Int64.Type},
            {"IS_RIDER_WAIT_OUTLIER", Int64.Type},
            {"IS_FULFILLMENT_OUTLIER", Int64.Type},
            {"IS_DELAYED_ORDER", Int64.Type},
            {"RATING", type number}
        }
    )
in
    ChangedTypes

// --- Query 2: Restaurant Performance Summary (VW_RESTAURANT_PERFORMANCE) ---
let
    Source = Oracle.Database("<ORACLE_HOST>:1521/<SERVICE_NAME>", [HierarchicalNavigation = true]),
    Schema = Source{[Schema = "<SCHEMA_USER>"]}[Data],
    VW_RESTAURANT_PERFORMANCE = Schema{[Name = "VW_RESTAURANT_PERFORMANCE"]}[Data]
in
    VW_RESTAURANT_PERFORMANCE

// --- Query 3: Monthly Trends (VW_MONTHLY_ORDER_TRENDS) ---
let
    Source = Oracle.Database("<ORACLE_HOST>:1521/<SERVICE_NAME>", [HierarchicalNavigation = true]),
    Schema = Source{[Schema = "<SCHEMA_USER>"]}[Data],
    VW_MONTHLY_ORDER_TRENDS = Schema{[Name = "VW_MONTHLY_ORDER_TRENDS"]}[Data]
in
    VW_MONTHLY_ORDER_TRENDS

// --- Query 4: Dedicated Date Table (DimDate) ---
let
    StartDate = #date(2024, 9, 1),
    EndDate = #date(2025, 1, 31),
    NumberOfDays = Duration.Days(EndDate - StartDate) + 1,
    Dates = List.Dates(StartDate, NumberOfDays, #duration(1, 0, 0, 0)),
    DateTable = Table.FromList(Dates, Splitter.SplitByNothing(), {"Date"}),
    TypedDate = Table.TransformColumnTypes(DateTable, {{"Date", type date}}),
    AddYearMonth = Table.AddColumn(TypedDate, "YearMonth", each Date.ToText([Date], "yyyy-MM"), type text),
    AddMonthName = Table.AddColumn(AddYearMonth, "MonthName", each Date.ToText([Date], "MMM yyyy"), type text),
    AddDayName = Table.AddColumn(AddMonthName, "DayName", each Date.ToText([Date], "dddd"), type text),
    AddIsWeekend = Table.AddColumn(AddDayName, "DayType", each if Date.DayOfWeek([Date], Day.Monday) >= 5 then "Weekend" else "Weekday", type text)
in
    AddIsWeekend
