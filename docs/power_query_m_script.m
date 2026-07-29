// ============================================================
// Austin Airbnb — Power Query (M) Cleaning & Transform Script
// Paste this into: Home > Advanced Editor (after loading listings.csv)
// Source: Inside Airbnb, Austin TX, snapshot 2026-06-22
// ============================================================

let
    Source = Csv.Document(File.Contents("listings.csv"),
        [Delimiter=",", Columns=19, Encoding=65001, QuoteStyle=QuoteStyle.Csv]),
    PromotedHeaders = Table.PromoteHeaders(Source, [PromoteAllScalars=true]),

    // --- Type casting ---
    TypedColumns = Table.TransformColumnTypes(PromotedHeaders, {
        {"id", Int64.Type}, {"host_id", Int64.Type},
        {"host_name", type text}, {"neighbourhood", type text},
        {"latitude", type number}, {"longitude", type number},
        {"room_type", type text}, {"price", type number},
        {"minimum_nights", Int64.Type}, {"number_of_reviews", Int64.Type},
        {"last_review", type date}, {"reviews_per_month", type number},
        {"calculated_host_listings_count", Int64.Type},
        {"availability_365", Int64.Type}, {"number_of_reviews_ltm", Int64.Type},
        {"license", type text}
    }),

    // --- Drop empty column (100% blank in this dataset) ---
    RemoveEmptyCol = Table.RemoveColumns(TypedColumns, {"neighbourhood_group"}),

    // --- Filter out rows with no price (8.6% of file — documented exclusion) ---
    FilterBlankPrice = Table.SelectRows(RemoveEmptyCol, each [price] <> null),

    // --- Flag extreme price outliers instead of deleting (top 1% = >$2,468) ---
    AddOutlierFlag = Table.AddColumn(FilterBlankPrice, "Is_Price_Outlier",
        each [price] > 2468, type logical),

    // --- Fill zero-review listings' review fields (blank = genuinely never reviewed) ---
    FillReviewsPerMonth = Table.ReplaceValue(AddOutlierFlag, null, 0,
        Replacer.ReplaceValue, {"reviews_per_month"}),

    AddNeverReviewedFlag = Table.AddColumn(FillReviewsPerMonth, "Is_Never_Reviewed",
        each [number_of_reviews] = 0, type logical),

    // --- Derived business columns ---
    AddOccupancy = Table.AddColumn(AddNeverReviewedFlag, "Estimated_Occupancy_Rate",
        each (365 - [availability_365]) / 365.0, type number),

    AddRevenue = Table.AddColumn(AddOccupancy, "Estimated_Annual_Revenue",
        each [price] * (365 - [availability_365]) * 0.7, type number),

    AddPriceTier = Table.AddColumn(AddRevenue, "Price_Tier",
        each if [price] < 134 then "Budget"
        else if [price] < 217 then "Mid"
        else if [price] < 363 then "Premium"
        else "Luxury", type text),

    AddActiveHost = Table.AddColumn(AddPriceTier, "Is_Active_Host",
        each [last_review] <> null and
             Duration.Days(Date.From(DateTime.LocalNow()) - [last_review]) <= 365,
        type logical),

    AddMultiListingHost = Table.AddColumn(AddActiveHost, "Is_Multi_Listing_Host",
        each [calculated_host_listings_count] > 1, type logical),

    AddHasLicense = Table.AddColumn(AddMultiListingHost, "Has_License",
        each [license] <> null and Text.Trim([license]) <> "", type logical),

    AddInactiveListing = Table.AddColumn(AddHasLicense, "Is_Inactive_Listing",
        each [availability_365] = 0, type logical),

    // --- Rename for model clarity ---
    RenameZip = Table.RenameColumns(AddInactiveListing, {{"neighbourhood", "zip_code"}})

in
    RenameZip

// ============================================================
// Documented exclusions/assumptions (mirror these in your report):
//   1. 974 rows with blank price excluded from revenue/price KPIs (8.6% of file)
//   2. Price outliers (>$2,468, top 1%) flagged, NOT removed — visible via slicer
//   3. Occupancy uses 0.7 factor (San Francisco Model) — modeled estimate, not actual bookings
//   4. "neighbourhood" field is actually ZIP code — renamed to zip_code for clarity
//   5. neighbourhood_group column dropped (100% null in source file)
// ============================================================
