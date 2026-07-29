# End-to-End BI Solution Design
## Austin Airbnb Market Intelligence Dashboard

**Data Source:** Inside Airbnb — Austin, TX (snapshot: 22 June 2026)
`https://data.insideairbnb.com/united-states/tx/austin/2026-06-22/visualisations/listings.csv`
License: CC BY 4.0 | Publisher: insideairbnb.com

**Verified against actual file — 11,320 listings.** Key data-profile findings baked into this design:

| Field | Finding | Design implication |
|---|---|---|
| `neighbourhood` | Contains **zip codes** (43 distinct), not named areas | Treat as geo dimension; optionally join to a zip→neighbourhood name lookup for readability |
| `neighbourhood_group` | 100% blank | Dropped from model entirely |
| `price` | 974 rows (8.6%) blank; range $8–$58,601; median $217 | Filter blanks before aggregation; cap/flag extreme outliers (>$2,468 = top 1%) rather than deleting |
| `last_review` / `reviews_per_month` | 1,869 rows (16.5%) blank = never reviewed | Real signal, not error — feeds the "Zero Review Listings %" KPI |
| `license` | 73% missing (8,236 of 11,320) | Strong candidate for a compliance/risk insight tile |
| `room_type` | Entire home/apt 83%, Private room 15%, Hotel/Shared room ~2% | Room type mix chart will be dominated by one category — plan visual accordingly |
| `calculated_host_listings_count` | 63.5% of listings belong to multi-listing hosts | Headline "market professionalization" stat for exec summary |
| `availability_365 = 0` | 599 listings | Likely inactive/delisted — decide filter vs. flag, document choice |

---

## 1. Solution Architecture

```
┌─────────────────┐     ┌──────────────┐     ┌─────────────────┐     ┌──────────────────┐
│  Inside Airbnb   │ --> │  Power Query │ --> │   Data Model    │ --> │  Power BI Report  │
│  (CSV, source of │     │  (ETL layer) │     │  (Star Schema)  │     │  (Exec Dashboard)  │
│  truth, raw)     │     │              │     │  + DAX Measures │     │  + KPIs + Insights │
└─────────────────┘     └──────────────┘     └─────────────────┘     └──────────────────┘
        │                                                                       │
        │                                                                       ▼
        │                                                              ┌──────────────────┐
        └──────────────────────────► GitHub Repo ◄────────────────────│  Publish to       │
           (raw data, PBIX, DAX docs, screenshots, README)             │  Power BI Service  │
                                                                        └──────────────────┘
```

**Layers:**
1. **Source layer** — raw `listings.csv` from Inside Airbnb (immutable, versioned in repo with snapshot date)
2. **Transform layer** — Power Query (M) handles cleaning, type casting, derived columns
3. **Model layer** — star schema with fact table + dimension tables, DAX measures for all KPIs
4. **Presentation layer** — multi-page Power BI report with exec summary + drill-down pages
5. **Delivery layer** — Power BI Service publish (or .pbix shared directly) + GitHub for reproducibility

---

## 2. Data Pipeline (ETL in Power Query)

### Step 1 — Ingest
- Get Data → Web/Text-CSV → paste the Inside Airbnb URL directly (keeps it live/refreshable) OR download and load locally for offline grading/demo reliability. **Recommendation: download a local copy and load from disk** — grading environments often don't have internet access, and Inside Airbnb URLs are dated (this exact file will be replaced by newer quarterly snapshots).

### Step 2 — Clean
- Remove currency symbols from `price`, cast to Decimal
- Handle nulls in `reviews_per_month` → replace with 0 (no reviews ≠ error)
- Handle nulls in `last_review` → flag as "Never Reviewed" via a derived column, don't delete rows
- Trim/clean `neighbourhood` text (Inside Airbnb data sometimes has inconsistent casing)
- Remove listings with `price = 0` (data errors, not real listings) — document this exclusion in your report

### Step 3 — Transform / Derive Columns
| New Column | Logic |
|---|---|
| `Estimated_Occupancy_Rate` | `(365 - availability_365) / 365` |
| `Estimated_Annual_Revenue` | `price * (365 - availability_365) * 0.7` |
| `Price_Tier` | Binned via **actual quartiles**: Budget <$134 · Mid $134–$217 · Premium $217–$363 · Luxury >$363 |
| `Is_Active_Host` | `last_review` within trailing 12 months → TRUE/FALSE |
| `Is_Multi_Listing_Host` | `calculated_host_listings_count > 1` |
| `Review_Recency_Days` | `TODAY() - last_review` |
| `Listing_Age_Proxy` | Based on earliest review date if available |

### Step 4 — Load
Load into the model as a single fact-like table, then split into star schema (below) inside Power BI's model view using **Manage Relationships**, or pre-split in Power Query using **Reference** queries.

---

## 3. Data Model — Star Schema

```
                    ┌───────────────────────┐
                    │   Dim_Neighbourhood    │
                    │  neighbourhood (PK)    │
                    │  neighbourhood_group   │
                    └───────────┬───────────┘
                                │
┌────────────────┐    ┌────────▼─────────┐    ┌─────────────────┐
│   Dim_RoomType   │────│  Fact_Listings    │────│    Dim_Host      │
│  room_type (PK)  │    │  listing_id (PK)  │    │  host_id (PK)    │
└────────────────┘    │  price            │    │  host_name       │
                       │  min_nights       │    │  listings_count  │
                       │  num_reviews      │    │  is_multi_host   │
                       │  availability_365 │    └─────────────────┘
                       │  reviews_per_month│
                       │  est_revenue      │              ┌────────────────┐
                       │  est_occupancy    │──────────────│   Dim_Date       │
                       │  FKs → all dims   │              │  (from last_review│
                       └───────────────────┘              │   for trend pages)│
                                                           └────────────────┘
```

- **Fact_Listings** = one row per listing (grain: listing_id)
- **Dim_Neighbourhood, Dim_RoomType, Dim_Host** = lookup tables built via `Reference` + `Remove Duplicates` in Power Query
- **Dim_Date** = disconnected calendar table (DAX `CALENDAR()`) for time-intelligence on `last_review` — needed because there's no transaction date field, so review-date trends are your best time-series proxy

---

## 4. DAX Measures (core set)

```dax
Total Listings = COUNTROWS(Fact_Listings)

Avg Daily Rate = AVERAGE(Fact_Listings[price])

Est Annual Revenue (Market) = SUM(Fact_Listings[Estimated_Annual_Revenue])

Est Occupancy Rate % = AVERAGE(Fact_Listings[Estimated_Occupancy_Rate])

Active Hosts % =
DIVIDE(
    CALCULATE(COUNTROWS(Fact_Listings), Fact_Listings[Is_Active_Host] = TRUE),
    [Total Listings]
)

Multi-Listing Host Share % =
DIVIDE(
    CALCULATE(COUNTROWS(Fact_Listings), Fact_Listings[Is_Multi_Listing_Host] = TRUE),
    [Total Listings]
)

Zero Review Listings % =
DIVIDE(
    CALCULATE(COUNTROWS(Fact_Listings), Fact_Listings[number_of_reviews] = 0),
    [Total Listings]
)

Review Velocity (Demand Proxy) = AVERAGE(Fact_Listings[reviews_per_month])

Price Premium Index =
VAR CityAvg = [Avg Daily Rate]
RETURN DIVIDE(AVERAGE(Fact_Listings[price]), CityAvg) - 1

Market Concentration (HHI) =
SUMX(
    Dim_Host,
    DIVIDE(Dim_Host[listings_count], [Total Listings]) ^ 2
)
```

---

## 5. Power BI Dashboard — Page Layout

**Page 1 — Executive Summary**
- KPI cards (top strip): Total Listings, Est. Market Revenue, Avg Daily Rate, Est. Occupancy %, Active Host %
- Map visual: listings by neighbourhood (bubble size = revenue, color = price tier)
- Trend line: review velocity over time (demand proxy)
- Top 5 / Bottom 5 neighbourhoods by revenue

**Page 2 — Pricing & Revenue Deep Dive**
- Price distribution histogram by room type
- Revenue by neighbourhood (bar chart, sortable)
- Price Premium Index by neighbourhood (diverging bar chart)
- Price tier breakdown (donut)

**Page 3 — Demand & Occupancy**
- Occupancy rate by neighbourhood and room type (heatmap matrix)
- Minimum nights vs. review velocity scatter (friction analysis)
- Review recency distribution

**Page 4 — Host & Market Structure**
- Multi-listing host share, HHI concentration gauge
- Host portfolio size distribution
- Active vs. inactive host split

**Page 5 — Actionable Insights (narrative page)**
- 4–6 insight tiles, each: finding → business implication → recommended action
- This page is what you'll lean on hardest in the viva — write it last, after seeing what the data actually shows

**Filters/Slicers (global, on every page):** Neighbourhood, Room Type, Price Tier, Min Nights range

---

## 6. GitHub Repository Structure

```
austin-airbnb-bi-dashboard/
│
├── README.md                     # Project overview, screenshots, how to run
├── data/
│   ├── raw/
│   │   └── austin_listings_2026-06-22.csv
│   └── processed/
│       └── (optional cleaned export for transparency)
│
├── powerbi/
│   └── Austin_Airbnb_Dashboard.pbix
│
├── docs/
│   ├── DAX_measures.md            # every measure + explanation
│   ├── data_dictionary.md         # column definitions, source, caveats
│   ├── methodology.md             # revenue estimation model, assumptions, limitations
│   └── kpi_framework.md           # the KPI table from this conversation
│
├── screenshots/
│   ├── exec_summary.png
│   ├── pricing_page.png
│   ├── demand_page.png
│   └── host_structure_page.png
│
├── report/
│   └── Project_Report.pdf         # or .docx — formal writeup
│
└── LICENSE                        # CC BY 4.0 attribution to Inside Airbnb required
```

**README.md should include:** project goal, data source + license attribution, tools used, how to reproduce (steps to open .pbix, refresh, or rebuild from raw CSV), screenshots, key findings summary, and a link back to insideairbnb.com per their attribution requirement.

---

## 7. Reproducibility Checklist

- [ ] Raw CSV committed with the exact snapshot date in the filename (data changes quarterly — pin your version)
- [ ] Data source URL and access date documented in README
- [ ] All Power Query transformation steps named descriptively (not "Changed Type 1, 2, 3...")
- [ ] DAX measures documented in a separate markdown file with plain-English explanation of each formula
- [ ] Assumptions/limitations section (especially the 0.7 occupancy factor — this is a modeled estimate, not verified booking data)
- [ ] `.pbix` file size check — if >25MB, note Git LFS may be needed for GitHub
- [ ] CC BY 4.0 attribution to Inside Airbnb included in report and repo

---

## 8. Report Structure (for submission)

1. Executive Summary
2. Problem Statement / Business Objective
3. Data Source & Description (with license/attribution)
4. Methodology (ETL steps, data model, KPI derivation logic — **be explicit about the revenue estimation model being a proxy**)
5. Dashboard Walkthrough (screenshots + explanation per page)
6. Key Findings & Actionable Insights
7. Limitations
8. Conclusion & Future Work (e.g., "with transaction-level data, replace estimated revenue with actuals")
9. Appendix: DAX measures, data dictionary

---

## 9. Likely Viva Questions (prep list)

- Why did you choose the 0.7 occupancy factor? *(San Francisco Model, industry-standard adjustment since Airbnb doesn't disclose real booking data)*
- Why is there no true "Revenue" field, and how did you handle that? *(explain the proxy-metric approach)*
- Walk me through your star schema — why split into these dimension tables?
- What's the grain of your fact table?
- How would you handle a listing with `availability_365 = 0`? *(likely delisted/inactive — worth flagging, not necessarily removing)*
- If you refreshed this dashboard next quarter, what would change and how would you show growth? *(need Dim_Date + a stored prior snapshot to compute deltas)*
- What are the biggest data quality risks in this dataset? *(self-reported host data, no verified transactions, review-based proxies undercount actual demand)*

---

## Next Steps

Once you download the actual CSV and load it into Power BI, some KPI thresholds (price tier quartiles, HHI benchmarks) should be recalculated against the real distribution rather than assumed — I've given you the framework and formulas, but the bin cutoffs should reflect your actual data once loaded.
