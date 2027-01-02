--
-- PostgreSQL database dump
--

\restrict D7Olf7MLmIXcMjVRZEAt9ua2CYmYgiMdC8FBxEiGnb98WzSYVBbQN1FekzhtFqy

-- Dumped from database version 18.3
-- Dumped by pg_dump version 18.3

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: create_comment(integer, integer, integer, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.create_comment(p_member_id integer, p_review_id integer, p_parent_comment_id integer, p_comment_text text) RETURNS integer
    LANGUAGE plpgsql
    AS $$
DECLARE
    v_review_author INTEGER;
    v_parent_review INTEGER;
    v_text          TEXT := BTRIM(COALESCE(p_comment_text, ''));
    v_new_id        INTEGER;
BEGIN
    IF p_member_id IS NULL OR NOT EXISTS (SELECT 1 FROM public.member m WHERE m.id = p_member_id) THEN
        RAISE EXCEPTION 'Member does not exist.';
    END IF;

    SELECT r.member_id INTO v_review_author FROM public.review r WHERE r.id = p_review_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review does not exist.';
    END IF;

    IF v_text = '' THEN
        RAISE EXCEPTION 'Comment text cannot be empty.';
    END IF;
    IF LENGTH(v_text) > 500 THEN
        RAISE EXCEPTION 'Comment text cannot be longer than 500 characters.';
    END IF;

    IF p_parent_comment_id IS NULL THEN
        -- top-level comment: the review author is not allowed
        IF p_member_id = v_review_author THEN
            RAISE EXCEPTION 'You cannot comment on your own review. You can reply to other members'' comments.';
        END IF;
    ELSE
        -- reply: parent must exist and belong to the same review
        SELECT c.review_id INTO v_parent_review FROM public.comment c WHERE c.id = p_parent_comment_id;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'The comment you are replying to does not exist.';
        END IF;
        IF v_parent_review <> p_review_id THEN
            RAISE EXCEPTION 'The comment you are replying to does not belong to this review.';
        END IF;
    END IF;

    INSERT INTO public.comment (review_id, parent_comment_id, member_id, comment_text)
    VALUES (p_review_id, p_parent_comment_id, p_member_id, v_text)
    RETURNING id INTO v_new_id;

    RETURN v_new_id;
END;
$$;


--
-- Name: create_review(integer, integer, integer, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.create_review(p_member_id integer, p_product_id integer, p_rating integer, p_review_text text) RETURNS integer
    LANGUAGE plpgsql
    AS $$
DECLARE
    v_new_id INTEGER;
    v_text   TEXT := BTRIM(COALESCE(p_review_text, ''));
BEGIN
    IF p_member_id IS NULL OR NOT EXISTS (SELECT 1 FROM public.member WHERE id = p_member_id) THEN
        RAISE EXCEPTION 'Member does not exist.';
    END IF;
    IF p_product_id IS NULL OR NOT EXISTS (SELECT 1 FROM public.product WHERE id = p_product_id) THEN
        RAISE EXCEPTION 'Product does not exist.';
    END IF;
    IF p_rating IS NULL OR p_rating < 1 OR p_rating > 5 THEN
        RAISE EXCEPTION 'Rating must be a whole number from 1 to 5.';
    END IF;
    IF v_text = '' THEN
        RAISE EXCEPTION 'Review text cannot be empty.';
    END IF;
    IF LENGTH(v_text) > 1000 THEN
        RAISE EXCEPTION 'Review text cannot be longer than 1000 characters.';
    END IF;

    -- must have ordered the product, and the order must be COMPLETED
    IF NOT EXISTS (
        SELECT 1
        FROM public.sale_order so
        JOIN public.sale_order_item soi ON soi.sale_order_id = so.id
        WHERE so.member_id = p_member_id
          AND soi.product_id = p_product_id
          AND so.status = 'COMPLETED'
    ) THEN
        RAISE EXCEPTION 'You can only review a product from a completed order.';
    END IF;

    IF EXISTS (SELECT 1 FROM public.review WHERE member_id = p_member_id AND product_id = p_product_id) THEN
        RAISE EXCEPTION 'You have already reviewed this product. Update your existing review instead.';
    END IF;

    INSERT INTO public.review (member_id, product_id, rating, review_text)
    VALUES (p_member_id, p_product_id, p_rating, v_text)
    RETURNING id INTO v_new_id;

    RETURN v_new_id;
END;
$$;


--
-- Name: delete_comment(integer, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.delete_comment(p_member_id integer, p_comment_id integer) RETURNS integer
    LANGUAGE plpgsql
    AS $$
DECLARE
    v_owner INTEGER;
BEGIN
    IF p_member_id IS NULL OR NOT EXISTS (SELECT 1 FROM public.member m WHERE m.id = p_member_id) THEN
        RAISE EXCEPTION 'Member does not exist.';
    END IF;

    SELECT c.member_id INTO v_owner FROM public.comment c WHERE c.id = p_comment_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Comment does not exist.';
    END IF;
    IF v_owner <> p_member_id THEN
        RAISE EXCEPTION 'You can only delete your own comments.';
    END IF;

    DELETE FROM public.comment WHERE id = p_comment_id;

    RETURN p_comment_id;
END;
$$;


--
-- Name: delete_review(integer, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.delete_review(p_member_id integer, p_review_id integer) RETURNS integer
    LANGUAGE plpgsql
    AS $$
DECLARE
    v_owner INTEGER;
BEGIN
    IF p_member_id IS NULL OR NOT EXISTS (SELECT 1 FROM public.member WHERE id = p_member_id) THEN
        RAISE EXCEPTION 'Member does not exist.';
    END IF;

    SELECT r.member_id INTO v_owner FROM public.review r WHERE r.id = p_review_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review does not exist.';
    END IF;
    IF v_owner <> p_member_id THEN
        RAISE EXCEPTION 'You can only delete your own reviews.';
    END IF;

    DELETE FROM public.review WHERE id = p_review_id;

    RETURN p_review_id;
END;
$$;


--
-- Name: get_comments(integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_comments(p_review_id integer) RETURNS TABLE(comment_id integer, review_id integer, parent_comment_id integer, member_id integer, username character varying, comment_text text, created_at timestamp without time zone, depth integer)
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM public.review r WHERE r.id = p_review_id) THEN
        RAISE EXCEPTION 'Review does not exist.';
    END IF;

    RETURN QUERY
    WITH RECURSIVE thread AS (
        SELECT c.id, c.review_id, c.parent_comment_id, c.member_id, c.comment_text, c.created_at,
               0 AS depth,
               ARRAY[c.id] AS path
        FROM public.comment c
        WHERE c.review_id = p_review_id
          AND c.parent_comment_id IS NULL
        UNION ALL
        SELECT ch.id, ch.review_id, ch.parent_comment_id, ch.member_id, ch.comment_text, ch.created_at,
               t.depth + 1,
               t.path || ch.id
        FROM public.comment ch
        JOIN thread t ON ch.parent_comment_id = t.id
    )
    SELECT t.id, t.review_id, t.parent_comment_id, t.member_id, m.username,
           t.comment_text, t.created_at, t.depth
    FROM thread t
    JOIN public.member m ON m.id = t.member_id
    ORDER BY t.path;
END;
$$;


--
-- Name: get_product_reviews(integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_product_reviews(p_product_id integer) RETURNS TABLE(review_id integer, member_id integer, username character varying, rating smallint, review_text text, created_at timestamp without time zone, updated_at timestamp without time zone, comment_count bigint)
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF p_product_id IS NULL OR NOT EXISTS (SELECT 1 FROM public.product p WHERE p.id = p_product_id) THEN
        RAISE EXCEPTION 'Product does not exist.';
    END IF;

    RETURN QUERY
    SELECT r.id, r.member_id, m.username, r.rating, r.review_text, r.created_at, r.updated_at,
           (SELECT COUNT(*) FROM public.comment c WHERE c.review_id = r.id)
    FROM public.review r
    JOIN public.member m ON m.id = r.member_id
    WHERE r.product_id = p_product_id
    ORDER BY r.created_at DESC, r.id DESC;
END;
$$;


--
-- Name: get_reviews(integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_reviews(p_member_id integer) RETURNS TABLE(review_id integer, member_id integer, username character varying, product_id integer, product_name character varying, image_url character varying, rating smallint, review_text text, created_at timestamp without time zone, updated_at timestamp without time zone, comment_count bigint)
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF p_member_id IS NULL OR NOT EXISTS (SELECT 1 FROM public.member m WHERE m.id = p_member_id) THEN
        RAISE EXCEPTION 'Member does not exist.';
    END IF;

    RETURN QUERY
    SELECT r.id,
           r.member_id,
           m.username,
           r.product_id,
           p.name,
           p.image_url,
           r.rating,
           r.review_text,
           r.created_at,
           r.updated_at,
           (SELECT COUNT(*) FROM public.comment c WHERE c.review_id = r.id)
    FROM public.review r
    JOIN public.member  m ON m.id = r.member_id
    JOIN public.product p ON p.id = r.product_id
    WHERE r.member_id = p_member_id
    ORDER BY r.created_at DESC, r.id DESC;
END;
$$;


--
-- Name: get_sale_order_summary(date, date, text, text, text, text, text, text, text, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_sale_order_summary(p_start_date date DEFAULT NULL::date, p_end_date date DEFAULT NULL::date, p_product_type text DEFAULT NULL::text, p_gender text DEFAULT NULL::text, p_status text DEFAULT NULL::text, p_age_group text DEFAULT NULL::text, p_group_by text DEFAULT 'none'::text, p_sort_by text DEFAULT NULL::text, p_sort_dir text DEFAULT NULL::text, p_limit integer DEFAULT NULL::integer) RETURNS TABLE(group_label text, order_id integer, order_datetime timestamp without time zone, customer_name text, gender text, age_group text, product_name text, product_type text, status text, quantity numeric, unit_price numeric, total_amount numeric, order_count bigint, customer_count bigint, avg_order_value numeric, summary_orders bigint, summary_revenue numeric, summary_customers bigint, summary_avg_order numeric)
    LANGUAGE plpgsql STABLE
    AS $$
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


--
-- Name: update_review(integer, integer, integer, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.update_review(p_member_id integer, p_review_id integer, p_rating integer, p_review_text text) RETURNS integer
    LANGUAGE plpgsql
    AS $$
DECLARE
    v_owner INTEGER;
    v_text  TEXT := BTRIM(COALESCE(p_review_text, ''));
BEGIN
    IF p_member_id IS NULL OR NOT EXISTS (SELECT 1 FROM public.member WHERE id = p_member_id) THEN
        RAISE EXCEPTION 'Member does not exist.';
    END IF;

    SELECT r.member_id INTO v_owner FROM public.review r WHERE r.id = p_review_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review does not exist.';
    END IF;
    IF v_owner <> p_member_id THEN
        RAISE EXCEPTION 'You can only update your own reviews.';
    END IF;

    IF p_rating IS NULL OR p_rating < 1 OR p_rating > 5 THEN
        RAISE EXCEPTION 'Rating must be a whole number from 1 to 5.';
    END IF;
    IF v_text = '' THEN
        RAISE EXCEPTION 'Review text cannot be empty.';
    END IF;
    IF LENGTH(v_text) > 1000 THEN
        RAISE EXCEPTION 'Review text cannot be longer than 1000 characters.';
    END IF;

    UPDATE public.review
       SET rating = p_rating,
           review_text = v_text,
           updated_at = NOW()
     WHERE id = p_review_id;

    RETURN p_review_id;
END;
$$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: comment; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.comment (
    id integer NOT NULL,
    review_id integer NOT NULL,
    parent_comment_id integer,
    member_id integer NOT NULL,
    comment_text text NOT NULL,
    created_at timestamp without time zone DEFAULT now() NOT NULL,
    CONSTRAINT ck_comment_text CHECK ((length(btrim(comment_text)) > 0))
);


--
-- Name: comment_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.comment_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: comment_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.comment_id_seq OWNED BY public.comment.id;


--
-- Name: member; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.member (
    id integer NOT NULL,
    username character varying(50) NOT NULL,
    email character varying(50) NOT NULL,
    dob date NOT NULL,
    password character varying(255) NOT NULL,
    role integer NOT NULL,
    gender character(1) NOT NULL
);


--
-- Name: member_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.member_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: member_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.member_id_seq OWNED BY public.member.id;


--
-- Name: member_role; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.member_role (
    id integer NOT NULL,
    name character varying(25)
);


--
-- Name: member_role_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.member_role_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: member_role_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.member_role_id_seq OWNED BY public.member_role.id;


--
-- Name: product; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.product (
    id integer NOT NULL,
    name character varying(255),
    description text,
    unit_price numeric NOT NULL,
    stock_quantity numeric DEFAULT 0 NOT NULL,
    country character varying(100),
    product_type character varying(50),
    image_url character varying(255) DEFAULT '/images/product.png'::character varying,
    manufactured_on timestamp without time zone
);


--
-- Name: product_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.product_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: product_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.product_id_seq OWNED BY public.product.id;


--
-- Name: review; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.review (
    id integer NOT NULL,
    member_id integer NOT NULL,
    product_id integer NOT NULL,
    rating smallint NOT NULL,
    review_text text NOT NULL,
    created_at timestamp without time zone DEFAULT now() NOT NULL,
    updated_at timestamp without time zone,
    CONSTRAINT ck_review_rating CHECK (((rating >= 1) AND (rating <= 5))),
    CONSTRAINT ck_review_text CHECK ((length(btrim(review_text)) > 0))
);


--
-- Name: review_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.review_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: review_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.review_id_seq OWNED BY public.review.id;


--
-- Name: sale_order; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sale_order (
    id integer NOT NULL,
    member_id integer,
    order_datetime timestamp without time zone NOT NULL,
    status character varying(10)
);


--
-- Name: sale_order_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.sale_order_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: sale_order_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.sale_order_id_seq OWNED BY public.sale_order.id;


--
-- Name: sale_order_item; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sale_order_item (
    id integer NOT NULL,
    sale_order_id integer NOT NULL,
    product_id integer NOT NULL,
    quantity numeric NOT NULL
);


--
-- Name: sale_order_item_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.sale_order_item_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: sale_order_item_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.sale_order_item_id_seq OWNED BY public.sale_order_item.id;


--
-- Name: comment id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comment ALTER COLUMN id SET DEFAULT nextval('public.comment_id_seq'::regclass);


--
-- Name: member id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member ALTER COLUMN id SET DEFAULT nextval('public.member_id_seq'::regclass);


--
-- Name: member_role id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member_role ALTER COLUMN id SET DEFAULT nextval('public.member_role_id_seq'::regclass);


--
-- Name: product id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.product ALTER COLUMN id SET DEFAULT nextval('public.product_id_seq'::regclass);


--
-- Name: review id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review ALTER COLUMN id SET DEFAULT nextval('public.review_id_seq'::regclass);


--
-- Name: sale_order id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order ALTER COLUMN id SET DEFAULT nextval('public.sale_order_id_seq'::regclass);


--
-- Name: sale_order_item id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order_item ALTER COLUMN id SET DEFAULT nextval('public.sale_order_item_id_seq'::regclass);


--
-- Name: comment comment_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comment
    ADD CONSTRAINT comment_pkey PRIMARY KEY (id);


--
-- Name: member member_email_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member
    ADD CONSTRAINT member_email_key UNIQUE (email);


--
-- Name: member member_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member
    ADD CONSTRAINT member_pkey PRIMARY KEY (id);


--
-- Name: member_role member_role_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member_role
    ADD CONSTRAINT member_role_pkey PRIMARY KEY (id);


--
-- Name: member member_username_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member
    ADD CONSTRAINT member_username_key UNIQUE (username);


--
-- Name: product product_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.product
    ADD CONSTRAINT product_pkey PRIMARY KEY (id);


--
-- Name: review review_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review
    ADD CONSTRAINT review_pkey PRIMARY KEY (id);


--
-- Name: sale_order_item sale_order_item_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order_item
    ADD CONSTRAINT sale_order_item_pkey PRIMARY KEY (id);


--
-- Name: sale_order sale_order_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order
    ADD CONSTRAINT sale_order_pkey PRIMARY KEY (id);


--
-- Name: comment uq_comment_id_review; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comment
    ADD CONSTRAINT uq_comment_id_review UNIQUE (id, review_id);


--
-- Name: review uq_review_member_product; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review
    ADD CONSTRAINT uq_review_member_product UNIQUE (member_id, product_id);


--
-- Name: idx_comment_parent; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_comment_parent ON public.comment USING btree (parent_comment_id);


--
-- Name: idx_comment_review; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_comment_review ON public.comment USING btree (review_id);


--
-- Name: idx_review_product; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_review_product ON public.review USING btree (product_id);


--
-- Name: comment fk_comment_member; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comment
    ADD CONSTRAINT fk_comment_member FOREIGN KEY (member_id) REFERENCES public.member(id);


--
-- Name: comment fk_comment_parent; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comment
    ADD CONSTRAINT fk_comment_parent FOREIGN KEY (parent_comment_id, review_id) REFERENCES public.comment(id, review_id) ON DELETE CASCADE;


--
-- Name: comment fk_comment_review; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comment
    ADD CONSTRAINT fk_comment_review FOREIGN KEY (review_id) REFERENCES public.review(id) ON DELETE CASCADE;


--
-- Name: member fk_member_role_id; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member
    ADD CONSTRAINT fk_member_role_id FOREIGN KEY (role) REFERENCES public.member_role(id);


--
-- Name: review fk_review_member; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review
    ADD CONSTRAINT fk_review_member FOREIGN KEY (member_id) REFERENCES public.member(id);


--
-- Name: review fk_review_product; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review
    ADD CONSTRAINT fk_review_product FOREIGN KEY (product_id) REFERENCES public.product(id);


--
-- Name: sale_order_item fk_sale_order_item_product; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order_item
    ADD CONSTRAINT fk_sale_order_item_product FOREIGN KEY (product_id) REFERENCES public.product(id);


--
-- Name: sale_order_item fk_sale_order_item_sale_order; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order_item
    ADD CONSTRAINT fk_sale_order_item_sale_order FOREIGN KEY (sale_order_id) REFERENCES public.sale_order(id);


--
-- Name: sale_order fk_sale_order_member; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order
    ADD CONSTRAINT fk_sale_order_member FOREIGN KEY (member_id) REFERENCES public.member(id);


--
-- PostgreSQL database dump complete
--

\unrestrict D7Olf7MLmIXcMjVRZEAt9ua2CYmYgiMdC8FBxEiGnb98WzSYVBbQN1FekzhtFqy

