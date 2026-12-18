# Customer Analytics & Churn Prediction (MySQL + Python)

An end-to-end customer analytics project on a UK online retailer's transaction data: MySQL schema design and cleaning, SQL-based business analysis and feature engineering, and a machine learning churn model.

**Status:** Week 1 complete (database design and data cleaning). Later weeks are in progress.

## Dataset
- **Online Retail II** (UCI Machine Learning Repository / Kaggle): transactions from a UK-based online retailer.
- **1,067,371 rows**, 1 Dec 2009 to 9 Dec 2011.
- The raw file is not stored in this repo (about 95 MB). Download it from the source above and place it in `data/`.

## Tech stack
MySQL 8.0 (Workbench), SQL (CTEs, window functions, views), Python (pandas, scikit-learn, XGBoost) planned.

## Project plan
| Week | Focus | Status |
|---|---|---|
| 1 | MySQL schema, data cleaning, ER diagram | Done |
| 2 | Business analysis in SQL (revenue trends, RFM, cohort retention) | In progress |
| 3 | Feature engineering in SQL, churn label, indexing | Planned |
| 4 | Machine learning in Python (churn model, SHAP) | Planned |
| 5 | Business impact and dashboard | Planned |
| 6 | Documentation and write-up | Planned |

## Week 1: Database design and data cleaning

### Schema
The flat CSV is loaded into a staging table, cleaned, then split into a normalized schema of five tables.

![ER diagram](images/er_diagram.png)

| Table | Rows | Description |
|---|---|---|
| `customers` | 5,875 | one row per customer |
| `countries` | 41 | country lookup |
| `products` | 4,633 | one row per stock code |
| `invoices` | 43,876 | one row per invoice (includes cancellation flag) |
| `invoice_lines` | 794,163 | one row per product line on an invoice |

### Raw data profile
| Metric | Value |
|---|---|
| Customers / invoices / products / countries | 5,942 / 53,628 / 5,132 / 43 |
| Rows with no customer ID | 243,007 (about 22.8%) |
| Cancellation lines (invoice starts with "C") | 19,494 |
| Rows with zero or negative price | 6,225 |
| Non-product stock codes (postage, fees, adjustments) | 6,093 |
| Exact duplicate rows | 34,335 |

### Cleaning decisions
| Rule | Decision | Rows remaining |
|---|---|---|
| Start | Raw data | 1,067,371 |
| R1 | Drop rows with no customer ID (customer-level analysis needs it) | 824,364 |
| R2 | Keep real products only (stock code starts with 5 digits) | 820,626 |
| R3 | Drop rows with unit price of 0 or less | 820,565 |
| R4 | Sales need quantity above 0; cancellations need quantity below 0 | 820,565 |
| R5 | Remove exact duplicate rows | **794,163** |

About 74.4% of raw rows are kept. Cancellations are kept (flagged `is_cancelled = 1`) so returns can be analysed separately.

### Validation
- Row counts of `invoice_lines` and the cleaned staging table match.
- No orphan foreign keys.
- Each invoice has exactly one customer and one country.
- 65 invoices have lines time-stamped 1 to 2 minutes apart; the earliest timestamp is used as the invoice date.
- Net revenue after cleaning: 16,358,614.54 (sales minus returns).

## Repository structure
```
sql/
  week1_setup.sql      staging load, profiling, cleaning, schema, validation
images/
  er_diagram.png       ER diagram of the normalized schema
data/                  place the downloaded CSV here (not tracked by git)
```

## How to reproduce (Week 1)
1. Install MySQL 8.0 and MySQL Workbench.
2. Download the Online Retail II CSV and save it locally.
3. Open `sql/week1_setup.sql`, change the file path in the `LOAD DATA` command, and run it step by step.
4. Compare your outputs with the numbers in this README.

## Author
**Vishal**

- LinkedIn: [linkedin.com/in/vishal-kumar-ab174a323]
- Email: vishalkumarscs24@gmail.com
