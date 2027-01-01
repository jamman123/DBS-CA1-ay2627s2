const productModel = require("../models/productModel");
const { toInt, handleError } = require("../utils/dbErrors");

const getAllProducts = async (req, res) => {
  try {
    const products = await productModel.getAllProducts();
    res.json({ success: true, products });
  } catch (err) {
    console.error(err);
    res.status(500).json({ success: false, message: "Server error." });
  }
};

const getProductById = async (req, res) => {
  try {
    const data = await productModel.getProductWithReviews(toInt(req.params.id));
    res.json({ success: true, ...data });
  } catch (err) {
    handleError(err, res);
  }
};

module.exports = { getAllProducts, getProductById };