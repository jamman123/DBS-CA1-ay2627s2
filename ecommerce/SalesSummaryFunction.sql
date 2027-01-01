-- ============================================
-- ADMIN DASHBOARD FUNCTION (Day 7)
-- get_sale_order_summary: joins member, sale_order, sale_order_item and product
-- and does all filtering, grouping, aggregation and sorting in the database.
--
-- Filters (NULL or '' = no filter):
--   p_start_date, p_end_date  order date range, both days inclusive
--   p_product_type            product category
--   p_gender                  'M' or 'F'
--   p_status                  'COMPLETED', 'PACKING', 'CANCELLED'
--   p_age_group               'Under 20', '20-29', '30-39', '40-49', '50 and above'
-- Grouping:
--   p_group_by  'none' (one row per order line), 'product', 'category',
--               'member', 'gender', 'age_group', 'status', 'month'
-- Sorting:
--   p_sort_by   'order_date', 'total_amount', 'quantity', 'order_count',
--               'avg_order_value', 'customer_name', 'status', 'label'
--   p_sort_dir  'asc' or 'desc' (default depends on p_sort_by)
--   p_limit     only the first N rows, e.g. top 5 products
--
-- Rules:
--   * amount = quantity x product.unit_price (order items store no price)
--   * CANCELLED orders are not sales: they are left out of grouped figures and
--     of the summary_* totals, unless p_status = 'CANCELLED' (or, for grouped
--     rows only, when grouping by status).
--   * summary_* columns are totals over the whole filtered data (not affected
--     by p_limit) and are repeated on every row, for the dashboard cards.
-- ============================================

DROP FUNCTION IF EXISTS public.get_sale_order_summary(DATE, DATE, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, INTEGER);

CREATE OR REPLACE FUNCTION public.get_sale_order_summary(
    p_start_date   DATE    DEFAULT NULL,
    p_end_date     DATE    DEFAULT NULL,
    p_product_type TEXT    DEFAULT NULL,
    p_gender       TEXT    DEFAULT NULL,
    p_status       TEXT    DEFAULT NULL,
    p_age_group    TEXT    DEFAULT NULL,
    p_group_by     TEXT    DEFAULT 'none',
    p_sort_by      TEXT    DEFAULT NULL,
    p_sort_dir     TEXT    DEFAULT NULL,
    p_limit        INTEGER DEFAULT NULL
) RETURNS TABLE (
    group_label       TEXT,
    order_id          INTEGER,
    order_datetime    TIMESTAMP,
    customer_name     TEXT,
    gender            TEXT,
    age_group         TEXT,
    product_name      TEXT,
    product_type      TEXT,
    status            TEXT,
    quantity          NUMERIC,
    unit_price        NUMERIC,
    total_amount      NUMERIC,
    order_count       BIGINT,
    customer_count    BIGINT,
    avg_order_value   NUMERIC,
    summary_orders    BIGINT,
    summary_revenue   NUMERIC,
    summary_customers BIGINT,
    summary_avg_order NUMERIC
)
LANGUAGE plpgsql STABLE AS $$
#variable_conflict use_column
DECLARE
    v_type   TEXT := NULLIF(BTRIM(p_product_type), '');
    v_gender TEXT := UPPER(NULLIF(BTRIM(p_gender), ''));
    v_status TEXT := UPPER(NULLIF(BTRIM(p_status), ''));
    v_age    TEXT := NULLIF(BTRIM(p_age_group), '');
    v_group  TEXT := LOWER(COALESCE(NULLIF(BTRIM(p_group_by), ''), 'none'));
    v_sort   TEXT := LOWER(NULLIF(BTRIM(p_sort_by), ''));
    v_dir    TEXT := LOWER(NULLIF(BTRIM(p_sort_dir), ''));
BEGIN
    IF p_start_date IS NOT NULL AND p_end_date IS NOT NULL AND p_start_date > p_end_date THEN
        RAISE EXCEPTION 'Start date cannot be after end date.';
    END IF;
    IF v_gender IS NOT NULL AND v_gender NOT IN ('M', 'F') THEN
        RAISE EXCEPTION 'Gender must be M or F.';
    END IF;
    IF v_status IS NOT NULL AND v_status NOT IN ('COMPLETED', 'PACKING', 'CANCELLED') THEN
        RAISE EXCEPTION 'Status must be COMPLETED, PACKING or CANCELLED.';
    END IF;
    IF v_age IS NOT NULL AND v_age NOT IN ('Under 20', '20-29', '30-39', '40-49', '50 and above') THEN
        RAISE EXCEPTION 'Unknown age group.';
    END IF;
    IF v_group NOT IN ('none', 'product', 'category', 'member', 'gender', 'age_group', 'status', 'month') THEN
        RAISE EXCEPTION 'Unknown group by option.';
    END IF;

    -- default sort: newest first for order lines, biggest spend first for groups
    v_sort := COALESCE(v_sort, CASE WHEN v_group = 'none' THEN 'order_date'
                                    WHEN v_group = 'month' THEN 'label'
                                    ELSE 'total_amount' END);
    IF v_sort NOT IN ('order_date', 'total_amount', 'quantity', 'order_count',
                      'avg_order_value', 'customer_name', 'status', 'label') THEN
        RAISE EXCEPTION 'Unknown sort option.';
    END IF;
    v_dir := COALESCE(v_dir, CASE WHEN v_sort IN ('customer_name', 'status', 'label') THEN 'asc' ELSE 'desc' END);
    IF v_dir NOT IN ('asc', 'desc') THEN
        RAISE EXCEPTION 'Sort direction must be asc or desc.';
    END IF;
    IF p_limit IS NOT NULL AND p_limit < 1 THEN
        RAISE EXCEPTION 'Limit must be at least 1.';
    END IF;

    RETURN QUERY
    WITH joined AS (
        SELECT soi.id                        AS item_id,
               so.id                         AS order_id,
               so.order_datetime             AS order_datetime,
               m.id                          AS member_id,
               m.username::TEXT              AS customer_name,
               m.gender::TEXT                AS gender,
               CASE
                   WHEN EXTRACT(YEAR FROM AGE(m.dob)) < 20 THEN 'Under 20'
                   WHEN EXTRACT(YEAR FROM AGE(m.dob)) < 30 THEN '20-29'
                   WHEN EXTRACT(YEAR FROM AGE(m.dob)) < 40 THEN '30-39'
                   WHEN EXTRACT(YEAR FROM AGE(m.dob)) < 50 THEN '40-49'
                   ELSE '50 and above'
               END                           AS age_group,
               p.id                          AS product_id,
               p.name::TEXT                  AS product_name,
               p.product_type::TEXT          AS product_type,
               so.status::TEXT               AS status,
               soi.quantity                  AS quantity,
               p.unit_price                  AS unit_price,
               soi.quantity * p.unit_price   AS amount
        FROM public.sale_order so
        JOIN public.member m            ON m.id = so.member_id
        JOIN public.sale_order_item soi ON soi.sale_order_id = so.id
        JOIN public.product p           ON p.id = soi.product_id
    ),
    filtered AS (
        SELECT j.*,
               (j.status IS DISTINCT FROM 'CANCELLED' OR v_status = 'CANCELLED') IS TRUE AS is_sale
        FROM joined j
        WHERE (p_start_date IS NULL OR j.order_datetime >= p_start_date)
          AND (p_end_date   IS NULL OR j.order_datetime <  p_end_date + 1)
          AND (v_type   IS NULL OR j.product_type = v_type)
          AND (v_gender IS NULL OR j.gender = v_gender)
          AND (v_status IS NULL OR j.status = v_status)
          AND (v_age    IS NULL OR j.age_group = v_age)
    ),
    totals AS (
        SELECT COUNT(DISTINCT f.order_id) FILTER (WHERE f.is_sale)       AS orders,
               COALESCE(SUM(f.amount) FILTER (WHERE f.is_sale), 0)       AS revenue,
               COUNT(DISTINCT f.member_id) FILTER (WHERE f.is_sale)      AS customers
        FROM filtered f
    ),
    keyed AS (
        SELECT f.*,
               CASE v_group
                   WHEN 'product'   THEN f.product_id::TEXT
                   WHEN 'category'  THEN f.product_type
                   WHEN 'member'    THEN f.member_id::TEXT
                   WHEN 'gender'    THEN f.gender
                   WHEN 'age_group' THEN f.age_group
                   WHEN 'status'    THEN f.status
                   WHEN 'month'     THEN TO_CHAR(f.order_datetime, 'YYYY-MM')
                   ELSE f.item_id::TEXT
               END AS group_key,
               CASE v_group
                   WHEN 'product'   THEN f.product_name
                   WHEN 'category'  THEN f.product_type
                   WHEN 'member'    THEN f.customer_name
                   WHEN 'gender'    THEN CASE f.gender WHEN 'M' THEN 'Male' WHEN 'F' THEN 'Female' ELSE f.gender END
                   WHEN 'age_group' THEN f.age_group
                   WHEN 'status'    THEN f.status
                   WHEN 'month'     THEN TO_CHAR(f.order_datetime, 'YYYY-MM')
               END AS label
        FROM filtered f
        WHERE v_group IN ('none', 'status') OR f.is_sale
    ),
    grouped AS (
        SELECT MAX(k.label)                                   AS group_label,
               -- order line columns are only meaningful when not grouping
               CASE WHEN v_group = 'none' THEN MAX(k.order_id) END       AS order_id,
               CASE WHEN v_group = 'none' THEN MAX(k.order_datetime) END AS order_datetime,
               CASE WHEN v_group IN ('none', 'member') THEN MAX(k.customer_name) END AS customer_name,
               CASE WHEN v_group IN ('none', 'member') THEN MAX(k.gender) END        AS gender,
               CASE WHEN v_group IN ('none', 'member') THEN MAX(k.age_group) END     AS age_group,
               CASE WHEN v_group IN ('none', 'product') THEN MAX(k.product_name) END AS product_name,
               CASE WHEN v_group IN ('none', 'product') THEN MAX(k.product_type) END AS product_type,
               CASE WHEN v_group = 'none' THEN MAX(k.status) END         AS status,
               SUM(k.quantity)                                AS quantity,
               CASE WHEN v_group IN ('none', 'product') THEN MAX(k.unit_price) END   AS unit_price,
               SUM(k.amount)                                  AS total_amount,
               COUNT(DISTINCT k.order_id)                     AS order_count,
               COUNT(DISTINCT k.member_id)                    AS customer_count,
               ROUND(SUM(k.amount) / NULLIF(COUNT(DISTINCT k.order_id), 0), 2) AS avg_order_value
        FROM keyed k
        GROUP BY k.group_key
    )
    SELECT g.group_label, g.order_id, g.order_datetime, g.customer_name, g.gender,
           g.age_group, g.product_name, g.product_type, g.status, g.quantity,
           g.unit_price, g.total_amount, g.order_count, g.customer_count,
           g.avg_order_value,
           t.orders, t.revenue, t.customers,
           COALESCE(ROUND(t.revenue / NULLIF(t.orders, 0), 2), 0)
    FROM grouped g
    CROSS JOIN totals t
    ORDER BY
        CASE WHEN v_dir = 'asc'  AND v_sort = 'order_date'      THEN g.order_datetime  END ASC  NULLS LAST,
        CASE WHEN v_dir = 'desc' AND v_sort = 'order_date'      THEN g.order_datetime  END DESC NULLS LAST,
        CASE WHEN v_dir = 'asc'  AND v_sort = 'total_amount'    THEN g.total_amount    END ASC,
        CASE WHEN v_dir = 'desc' AND v_sort = 'total_amount'    THEN g.total_amount    END DESC,
        CASE WHEN v_dir = 'asc'  AND v_sort = 'quantity'        THEN g.quantity        END ASC,
        CASE WHEN v_dir = 'desc' AND v_sort = 'quantity'        THEN g.quantity        END DESC,
        CASE WHEN v_dir = 'asc'  AND v_sort = 'order_count'     THEN g.order_count     END ASC,
        CASE WHEN v_dir = 'desc' AND v_sort = 'order_count'     THEN g.order_count     END DESC,
        CASE WHEN v_dir = 'asc'  AND v_sort = 'avg_order_value' THEN g.avg_order_value END ASC,
        CASE WHEN v_dir = 'desc' AND v_sort = 'avg_order_value' THEN g.avg_order_value END DESC,
        CASE WHEN v_dir = 'asc'  AND v_sort = 'customer_name'   THEN g.customer_name   END ASC  NULLS LAST,
        CASE WHEN v_dir = 'desc' AND v_sort = 'customer_name'   THEN g.customer_name   END DESC NULLS LAST,
        CASE WHEN v_dir = 'asc'  AND v_sort = 'status'          THEN g.status          END ASC  NULLS LAST,
        CASE WHEN v_dir = 'desc' AND v_sort = 'status'          THEN g.status          END DESC NULLS LAST,
        CASE WHEN v_dir = 'asc'  AND v_sort = 'label'           THEN g.group_label     END ASC  NULLS LAST,
        CASE WHEN v_dir = 'desc' AND v_sort = 'label'           THEN g.group_label     END DESC NULLS LAST,
        g.group_label, g.order_id, g.product_name
    LIMIT p_limit;
END;
$$;
