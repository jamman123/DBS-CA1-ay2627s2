const reviewModel = require("../models/reviewModel");

// The member is always taken from the verified token, never from the request body.

// Turn request values into integers, or null if they are not whole numbers.
// The database function then reports a proper validation message.
const toInt = (value) => {
  if (value === undefined || value === null || value === "") return null;
  const n = Number(value);
  return Number.isInteger(n) ? n : null;
};

// Messages raised inside the database functions (RAISE EXCEPTION) have the
// SQLSTATE P0001. Those are validation messages meant for the user.
const handleError = (err, res) => {
  if (err.code === "P0001") {
    return res.status(400).json({ success: false, message: err.message });
  }
  console.error(err);
  return res.status(500).json({ success: false, message: "Server error." });
};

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
