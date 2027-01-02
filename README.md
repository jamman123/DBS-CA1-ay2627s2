# ST0525 DBS CA1: Stainless Steel Bottle Shop

Node.js, Express and PostgreSQL online shop with review management, comment management and an admin sales dashboard.

## Prerequisites
- Node.js 18 or later
- PostgreSQL 14 or later (with pgAdmin or psql)

## Setup

1. **Create the database** (in pgAdmin or psql):
   ```sql
   CREATE DATABASE ecommerce;
   ```
2. **Create tables and seed data.** Connect to `ecommerce` and run, in order:
   1. `ecommerce/CreateDbTable.sql` (creates all tables, including `review` and `comment`)
   2. `ecommerce/SeedData.sql`
3. **Create the functions and stored procedures.** Run `ecommerce/ReviewFunctions.sql`, `ecommerce/CommentFunctions.sql` and `ecommerce/SalesSummaryFunction.sql`. A combined export of the database (functions and table definitions) is in `functions_&_stored_procedures.sql`.
4. **Configure environment variables.** In the `ecommerce` folder, copy `.env.example` to `.env` and fill in your own values:
   ```
   PORT=3000
   DB_HOST=localhost
   DB_PORT=5432
   DB_USER=postgres
   DB_PASSWORD=<your postgres password>
   DB_NAME=ecommerce
   JWT_SECRET=<any long random string>
   JWT_EXPIRES_IN=24h
   ```
5. **Install and run:**
   ```powershell
   cd ecommerce
   npm install
   npm start
   ```
   Open http://localhost:3000

## Test accounts
All seeded members use the password `Password1!`.
- Admin: `admin`
- Customers: for example `johnsmith`, `janetaylor`

## Pages
| Page | Who |
|---|---|
| `/auth/login`, `/auth/register` | Everyone |
| `/product/retrieve` | Members (products). `/product/retrieve/?id=1` shows a product's reviews and comments |
| `/review/create`, `/review/retrieve/all`, `/review/update?id=`, `/review/delete?id=` | Members |
| `/admin/dashboard/salesOrderSummary` | Admin only |

## Database design
See [docs/DatabaseDesign.md](docs/DatabaseDesign.md) for the ERD, constraints and assumptions.

- `review`: one review per member per product, rating 1 to 5.
- `comment`: belongs to a review. `parent_comment_id` makes replies nest to any depth. Deleting a review or a comment cascades to its comments or replies.

## Status
All features below are complete.
- [x] Database design (review and comment tables)
- [x] Review functions: `create_review`, `update_review`, `delete_review`, `get_reviews`
- [x] Comment functions: `create_comment`, `get_comments`, `delete_comment`
- [x] Review pages (create, view, update, delete)
- [x] Comments and replies on the product page (`/product/retrieve/?id=`)
- [x] `get_sale_order_summary` and the admin dashboard (filter, group, sort, Export CSV)

## Project structure
```
ecommerce/
  app.js            Express server and page routes
  config/           Database connection
  controllers/      Request handlers
  models/           Database access
  routes/           API routes
  middleware/       Auth middleware
  public/           HTML, CSS and JS pages
  CreateDbTable.sql Schema
  SeedData.sql      Sample data
docs/               Design documentation
```
