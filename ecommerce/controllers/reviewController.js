const reviewModel = require("../models/reviewModel");
const { toInt, handleError } = require("../utils/dbErrors");

// The member is always taken from the verified token, never from the request body.

const createReview = async (req, res) => {
  const { productId, rating, reviewText } = req.body;
  try {
    const id = await reviewModel.createReview(
      req.user.id, toInt(productId), toInt(rating), reviewText
    );
    res.status(201).json({ success: true, message: "Review created successfully.", reviewId: id });
  } catch (err) {
    handleError(err, res);
  }
};

const getReviews = async (req, res) => {
  try {
    const reviews = await reviewModel.getReviews(req.user.id);
    res.json({ success: true, reviews });
  } catch (err) {
    handleError(err, res);
  }
};

const updateReview = async (req, res) => {
  const { reviewId, rating, reviewText } = req.body;
  try {
    await reviewModel.updateReview(
      req.user.id, toInt(reviewId), toInt(rating), reviewText
    );
    res.json({ success: true, message: "Review updated successfully." });
  } catch (err) {
    handleError(err, res);
  }
};

const deleteReview = async (req, res) => {
  const { reviewId } = req.body;
  try {
    await reviewModel.deleteReview(req.user.id, toInt(reviewId));
    res.json({ success: true, message: "Review and its comments deleted successfully." });
  } catch (err) {
    handleError(err, res);
  }
};

module.exports = { createReview, getReviews, updateReview, deleteReview };
