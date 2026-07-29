# Austin Airbnb Market Intelligence Dashboard

A Power BI executive dashboard analyzing Austin's Airbnb market — pricing, occupancy, revenue estimates, and host structure, built from Inside Airbnb open data.

## Project overview

This project transforms raw Airbnb listings data into an interactive business intelligence dashboard, covering:
- Market-wide KPIs (listings, pricing, estimated revenue, occupancy, host structure)
- Geographic revenue distribution across Austin zip codes
- Room type and pricing analysis
- Host professionalization and market concentration metrics
- A live what-if parameter to stress-test the revenue estimation model

## Data source

**Inside Airbnb** — Austin, TX (snapshot: 22 June 2026)
`https://data.insideairbnb.com/united-states/tx/austin/2026-06-22/visualisations/listings.csv`
License: CC BY 4.0 | Publisher: [insideairbnb.com](http://insideairbnb.com)

## Tools used

- Power BI Desktop (data modeling, DAX, visualization)
- Power Query (M) for ETL
- GitHub for version control and reproducibility

## Repository structure

```
austin-airbnb-bi-dashboard/
├── data/raw/              Raw source CSV (dated snapshot)
├── powerbi/                The .pbix dashboard file
├── docs/                   DAX measures, Power Query script, theme file, solution design doc
├── screenshots/            Dashboard screenshots
├── report/                 Final project report
└── README.md
```

## How to reproduce

1. Clone this repository
2. Open `powerbi/Austin_Airbnb_Dashboard.pbix` in Power BI Desktop
3. If prompted, point the data source to `data/raw/austin_listings_2026-06-22.csv`
4. All transformations are pre-applied via Power Query (see `docs/power_query_m_script.m` for the full script)
5. All DAX measures are documented in `docs/DAX_measures.dax`

## Key findings

- **Market is highly professionalized**: 63.5% of listings belong to hosts with multiple properties, not casual home-sharers
- **Entire home/apt dominates supply**: 83% of listings, with private rooms making up most of the remainder
- **Regulatory compliance gap**: 73% of listings have no license number on file
- **16.5% of listings have zero reviews**, a mix of new supply and low-performing listings

## Methodology notes and limitations

- Estimated occupancy and revenue use a modeled 0.7 occupancy factor (San Francisco Model) applied to `365 − availability_365`, since Airbnb does not publish actual booking/transaction data. This is a proxy, not verified revenue — see `docs/methodology.md` for full detail.
- The `neighbourhood` field in the source data is actually ZIP code, not a named neighbourhood.
- 8.6% of listings had blank prices and were excluded from price/revenue calculations.
- Price outliers (top 1%, >$2,468/night) are flagged, not deleted, and excluded from average-price visuals via a visual-level filter.

## Author

TRISHA YADAV


## License

Dashboard and analysis are original work. Underlying data is licensed CC BY 4.0 by Inside Airbnb — attribution required for any reuse.
