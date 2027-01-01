const commentModel = require("../models/commentModel");
const { toInt, handleError } = require("../utils/dbErrors");

// The member is always taken from the verified token, never from the request body.

const createComment = async (req, res) => {
  const { reviewId, parentCommentId, commentText } = req.body;
  try {
    const empty = parentCommentId === undefined || parentCommentId === null || parentCommentId === "";
    // an invalid parent id must not silently become a top-level comment
    const parentId = empty ? null : toInt(parentCommentId) ?? -1;
    const id = await commentModel.createComment(
      req.user.id, toInt(reviewId), parentId, commentText
    );
    res.status(201).json({ success: true, message: "Comment posted.", commentId: id });
  } catch (err) {
    handleError(err, res);
  }
};

const getComments = async (req, res) => {
  try {
    const comments = await commentModel.getComments(toInt(req.params.reviewId));
    res.json({ success: true, comments });
  } catch (err) {
    handleError(err, res);
  }
};

const deleteComment = async (req, res) => {
  try {
    await commentModel.deleteComment(req.user.id, toInt(req.body.commentId));
    res.json({ success: true, message: "Comment deleted." });
  } catch (err) {
    handleError(err, res);
  }
};

module.exports = { createComment, getComments, deleteComment };
