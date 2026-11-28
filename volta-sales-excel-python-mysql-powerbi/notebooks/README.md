# Volta Sales: Excel → Python → MySQL → Power BI

An end-to-end practice project: take a deliberately messy sales export, clean it, store it in a proper database and report on it in Power BI.

> **About the data:** the dataset is synthetic. "Volta Electronics" is a fictional Ghanaian electronics retailer, not a real business, and every name, phone number and email is made up. The data quality problems were built in on purpose so there would be something real to clean.

![Volta Sales dashboard](images/dashboard.png)

## Why I built this

A mentor advised me to use many different analytics tools whenever I take on a project. This project links four of them the way a real workflow does, and it is about practising that workflow end to end. It is not about answering a business question, so I make no claims about the "findings" of a synthetic business.

![Pipeline](images/pipeline.png)

| Step | Tool | Role |
|---|---|---|
| 1 | Excel | First clean-up pass. Every action is recorded in a `Log` sheet, and items Excel couldn't handle were marked "needs python". |
| 2 | Python (pandas) | The hard cases: duplicates, misspelled names, broken phone numbers, damaged order IDs. |
| 3 | MySQL | A proper 4-table schema with keys and constraints. |
| 4 | Python (SQLAlchemy) | A script that loads the clean data into MySQL. |
| 5 | Power BI | A dashboard with region and date slicers. |

## The data

About 1,700 sales rows in one raw Excel export, with problems such as:

- exact and near-duplicate rows
- phone numbers in many formats (`+233…`, spaces, letters in place of digits, missing leading zero)
- misspelled, upper-case, reversed ("Last, First") and missing customer names
- damaged order IDs (`ORD 1012`, `ord-1004`, `ORD-1002A`, missing IDs)
- mixed date formats, and delivery dates before order dates
- blank or inconsistent statuses, regions, categories and payment methods
- one staff purchase mixed in with customer sales

The raw export and my Excel log are in `data/volta_sales_raw_and_excel_log.xlsx`.

![Raw vs semi-cleaned in Excel](images/excel_before_after.png)

## Cleaning (Python)

Notebook: `notebooks/01_cleaning.ipynb`. Some of the techniques used:

- **Validate, don't guess.** Phones and emails are cleaned with rules, then checked against a pattern. Anything that still fails becomes blank, because a blank is better than a wrong value.
- **Phone number as a second witness.** The same phone appearing on several rows lets me recover a blank or misspelled customer name (using the most frequent full name and `difflib` similarity).
- **Neighbour rule for order IDs.** A damaged ID is recovered only when the IDs on either side of it agree. I tested the rule on IDs I had hidden on purpose: 190 of 191 were recovered correctly.
- **Contradictions are blanked, not "fixed".** Delivery dates before the order date (or more than 14 days after it) and delivery dates on cancelled orders are set to blank.
- **Duplicates in three passes:** exact copies (92), the same order line with conflicting details, where I keep the most complete row (4), and a copy that had lost its order ID (1).
- **Everything removed is kept.** `removed_rows.csv` lists all 98 removed rows with the reason for each. Backup `_raw` columns keep the original values next to the cleaned ones.
- **13 final checks** (for example: no negative discounts, totals match quantity × price) all pass. A `needs_review` flag marks the 244 rows that still have a blank in a key field.

Result: 1,742 raw rows → **1,644** clean rows.

## Database design (MySQL)

Schema: `sql/01_create_schema.sql`. Four tables: `products`, `customers`, `orders`, `order_items`, linked by foreign keys.

![Data model](images/model_view.png)

Design decisions:

- `delivery_date` is on `order_items`, not `orders`: 78 of the 106 multi-line orders have different delivery dates per line.
- Customers are identified by phone number. Orders with no phone have a `NULL` customer (133 orders).
- 8 orders had no recoverable ID, so they get placeholder IDs `ORD-NA01` to `ORD-NA08` and stay in the data.
- Money is `DECIMAL`, not `FLOAT`. The database is `utf8mb4` because the notes column contains emoji.

Loading: `notebooks/02_load_mysql.ipynb` uses SQLAlchemy and PyMySQL. The password is typed into a hidden `getpass` prompt, so no credentials are stored anywhere in this repo.

## Power BI

File: `powerbi/Volta_Sales.pbix`. The dashboard has seven visuals plus region and order-date slicers: revenue by order outcome, by category, by month, by region, by sales rep and by customer (top 10), and four headline cards.

Power BI reads CSV exports of the four MySQL tables (written by a short Python cell). My first attempt at the native MySQL connector hit a driver problem on my machine, so I used the exports. The data still comes from MySQL.

Measures and calculated columns:

```DAX
Gross Revenue   = SUM(pbi_order_items[total_ghs])

Net Revenue     = CALCULATE(SUM(pbi_order_items[total_ghs]),
                    NOT(pbi_orders[status] IN {"Cancelled", "Returned"}))

Lost Revenue    = [Gross Revenue] - [Net Revenue]

Net Orders      = CALCULATE(DISTINCTCOUNT(pbi_orders[order_id]),
                    NOT(pbi_orders[status] IN {"Cancelled", "Returned"}))

Net Units       = CALCULATE(SUM(pbi_order_items[qty]),
                    NOT(pbi_orders[status] IN {"Cancelled", "Returned"}))

Avg Order Value = DIVIDE([Net Revenue], [Net Orders])

-- calculated columns: label unmatched rows "Unknown" instead of (Blank)
Region (full)   = COALESCE(RELATED(pbi_customers[region]), "Unknown")      -- on pbi_orders
Category (full) = COALESCE(RELATED(pbi_products[category]), "Unknown")     -- on pbi_order_items
```

Net revenue excludes Cancelled and Returned orders. Pending orders and orders with a blank status are included.

## Reconciliation: do the numbers tie out?

| Check | Result |
|---|---|
| Control total in Python (`total_ghs`) | GH₵ 5,251,195.44 |
| Control total in MySQL (`SUM(total_ghs)`) | GH₵ 5,251,195.44 |
| Rows loaded: products / customers / orders / order_items | 23 / 266 / 1,503 / 1,644 |
| Power BI Gross Revenue | GH₵ 5.25M |
| Power BI Net + Lost = Gross | GH₵ 4.48M + 0.77M = 5.25M |

![Python reconciliation](images/python_reconciliation.png)

**A mistake the checks caught:** the Power BI Orders card said 1,481 while MySQL had 1,503. A step I had added in Power Query filtered out rows with a blank order date, which silently dropped 22 orders. Removing the filter fixed it. I found it only because I compared the dashboard's count with the database.

## Judgement calls and known limitations

- 52 order lines have no product. I kept them (shown as "Unknown") rather than delete real revenue.
- 17 orders have a blank status that I did not guess. They count as net revenue.
- 8 totals differ from quantity × price × (1 − discount) by up to GH₵ 0.50 (cashier rounding). I kept them as recorded.
- 4 near-duplicate pairs were resolved by keeping the most complete row. This is a judgement, not a certainty.
- Two phone numbers still map to more than one name variant and would need a manual review.
- The "revenue by customer" chart groups by name, so two different customers with the same name would show as one bar.
- Power BI reads CSV exports, not a live MySQL connection (see above).

## Repository contents

```
notebooks/01_cleaning.ipynb       cleaning in pandas
notebooks/02_load_mysql.ipynb     loads the clean data into MySQL
sql/01_create_schema.sql          database schema
data/volta_sales_raw_and_excel_log.xlsx   raw export + my Excel log
data/volta_sales_clean.csv        clean data (1,644 rows)
data/removed_rows.csv             the 98 removed rows, with reasons
powerbi/Volta_Sales.pbix          the dashboard
images/                           screenshots used in this README
```

## How to run it

1. Run `sql/01_create_schema.sql` in MySQL (8.0.16 or later).
2. `pip install -r requirements.txt`
3. Open `notebooks/01_cleaning.ipynb` and run all cells (adjust the file path in the first cells if needed). It writes the clean CSVs.
4. Open `notebooks/02_load_mysql.ipynb` and run all cells. It asks for your MySQL password in a hidden prompt.

## Skills practised

Excel data cleaning with a change log · pandas cleaning and validation · regex · fuzzy matching · relational schema design · SQL constraints and joins · loading data with SQLAlchemy · Power BI data modelling, DAX measures and dashboard design · reconciling numbers across tools
