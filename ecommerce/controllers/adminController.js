const adminModel = require("../models/adminModel");
const { toInt, handleError } = require("../utils/dbErrors");

const text = (value) => (typeof value === "string" && value !== "" ? value : null);

const getSaleOrderSummary = async (req, res) => {
  const q = req.query;
  try {
    const rows = await adminModel.getSaleOrderSummary({
      startDate: text(q.startDate),
      endDate: text(q.endDate),
      productType: text(q.productType),
      gender: text(q.gender),
      status: text(q.status),
      ageGroup: text(q.ageGroup),
      groupBy: text(q.groupBy),
      sortBy: text(q.sortBy),
      sortDir: text(q.sortDir),
      // anything that is not a whole number is rejected by the function (0 < 1)
      limit: text(q.limit) === null ? null : toInt(q.limit) ?? 0,
    });
    res.json({ success: true, data: rows });
  } catch (err) {
    // 22007 / 22008: the text was not a valid date
    if (err.code === "22007" || err.code === "22008") {
      return res.status(400).json({ success: false, message: "Invalid date." });
    }
    handleError(err, res);
  }
};

module.exports = { getSaleOrderSummary };
