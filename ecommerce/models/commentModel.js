const { query } = require("../config/database");

// All validation and access control lives in CommentFunctions.sql.

const createComment = async (memberId, reviewId, parentCommentId, commentText) => {
  const result = await query(
    "SELECT public.create_comment($1, $2, $3, $4) AS id",
    [memberId, reviewId, parentCommentId, commentText]
  );
  return result.rows[0].id;
};

const getComments = async (reviewId) => {
  const result = await query("SELECT * FROM public.get_comments($1)", [reviewId]);
  return result.rows;
};

const deleteComment = async (memberId, commentId) => {
  const result = await query(
    "SELECT public.delete_comment($1, $2) AS id",
    [memberId, commentId]
  );
  return result.rows[0].id;
};

module.exports = { createComment, getComments, deleteComment };
