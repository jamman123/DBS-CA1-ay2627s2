-- ============================================
-- COMMENT FUNCTIONS (Day 4)
-- All validation, access control and error handling lives here. Errors are
-- raised with RAISE EXCEPTION so the application can show the message.
-- ============================================

DROP FUNCTION IF EXISTS public.create_comment(INTEGER, INTEGER, INTEGER, TEXT);
DROP FUNCTION IF EXISTS public.get_comments(INTEGER);
DROP FUNCTION IF EXISTS public.delete_comment(INTEGER, INTEGER);

-- --------------------------------------------
-- create_comment(member, review, parent comment or NULL, text) -> new comment id
--   parent NULL      => top-level comment on the review
--   parent NOT NULL  => reply to that comment (must be on the same review)
-- Rule: the review author may NOT write a top-level comment on their own
--       review, but may reply to comments.
-- --------------------------------------------
CREATE OR REPLACE FUNCTION public.create_comment(
    p_member_id         INTEGER,
    p_review_id         INTEGER,
    p_parent_comment_id INTEGER,
    p_comment_text      TEXT
) RETURNS INTEGER
LANGUAGE plpgsql AS $$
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

-- --------------------------------------------
-- get_comments(review) -> all comments of a review as a tree, flattened in
-- display order (each comment is followed by its replies). depth 0 = top-level.
-- --------------------------------------------
CREATE OR REPLACE FUNCTION public.get_comments(
    p_review_id INTEGER
) RETURNS TABLE (
    comment_id        INTEGER,
    review_id         INTEGER,
    parent_comment_id INTEGER,
    member_id         INTEGER,
    username          VARCHAR,
    comment_text      TEXT,
    created_at        TIMESTAMP,
    depth             INTEGER
)
LANGUAGE plpgsql AS $$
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

-- --------------------------------------------
-- delete_comment(member, comment) -> deleted comment id
-- Only the comment's author may delete it. Its replies are removed by
-- ON DELETE CASCADE so no orphaned replies remain.
-- --------------------------------------------
CREATE OR REPLACE FUNCTION public.delete_comment(
    p_member_id  INTEGER,
    p_comment_id INTEGER
) RETURNS INTEGER
LANGUAGE plpgsql AS $$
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
