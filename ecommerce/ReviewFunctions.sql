-- ============================================
-- REVIEW FUNCTIONS (Day 3)
-- All validation and error handling lives here. Errors are raised with
-- RAISE EXCEPTION so the application can show the message to the user.
-- ============================================

DROP FUNCTION IF EXISTS public.create_review(INTEGER, INTEGER, INTEGER, TEXT);
DROP FUNCTION IF EXISTS public.update_review(INTEGER, INTEGER, INTEGER, TEXT);
DROP FUNCTION IF EXISTS public.delete_review(INTEGER, INTEGER);
DROP FUNCTION IF EXISTS public.get_reviews(INTEGER);

-- --------------------------------------------
-- create_review(member, product, rating, text) -> new review id
-- --------------------------------------------
CREATE OR REPLACE FUNCTION public.create_review(
    p_member_id   INTEGER,
    p_product_id  INTEGER,
    p_rating      INTEGER,
    p_review_text TEXT
) RETURNS INTEGER
LANGUAGE plpgsql AS $$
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

-- --------------------------------------------
-- update_review(member, review, rating, text) -> review id
-- --------------------------------------------
CREATE OR REPLACE FUNCTION public.update_review(
    p_member_id   INTEGER,
    p_review_id   INTEGER,
    p_rating      INTEGER,
    p_review_text TEXT
) RETURNS INTEGER
LANGUAGE plpgsql AS $$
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

-- --------------------------------------------
-- delete_review(member, review) -> deleted review id
-- Comments and replies are removed by ON DELETE CASCADE.
-- --------------------------------------------
CREATE OR REPLACE FUNCTION public.delete_review(
    p_member_id INTEGER,
    p_review_id INTEGER
) RETURNS INTEGER
LANGUAGE plpgsql AS $$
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

-- --------------------------------------------
-- get_reviews(member) -> all of the member's reviews, newest first
-- --------------------------------------------
CREATE OR REPLACE FUNCTION public.get_reviews(
    p_member_id INTEGER
) RETURNS TABLE (
    review_id     INTEGER,
    member_id     INTEGER,
    username      VARCHAR,
    product_id    INTEGER,
    product_name  VARCHAR,
    image_url     VARCHAR,
    rating        SMALLINT,
    review_text   TEXT,
    created_at    TIMESTAMP,
    updated_at    TIMESTAMP,
    comment_count BIGINT
)
LANGUAGE plpgsql AS $$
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

-- --------------------------------------------
-- get_product_reviews(product) -> every review of a product, newest first
-- (used by the single product page)
-- --------------------------------------------
DROP FUNCTION IF EXISTS public.get_product_reviews(INTEGER);
CREATE OR REPLACE FUNCTION public.get_product_reviews(
    p_product_id INTEGER
) RETURNS TABLE (
    review_id     INTEGER,
    member_id     INTEGER,
    username      VARCHAR,
    rating        SMALLINT,
    review_text   TEXT,
    created_at    TIMESTAMP,
    updated_at    TIMESTAMP,
    comment_count BIGINT
)
LANGUAGE plpgsql AS $$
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
