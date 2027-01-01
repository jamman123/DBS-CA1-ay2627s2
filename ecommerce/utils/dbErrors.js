// Shared helpers for controllers that call database functions.

// Turn request values into integers, or null if they are not whole numbers.
// The database function then reports a proper validation message.
const toInt = (value) => {
  if (value === undefined || value === null || value === "") return null;
  const n = Number(value);
  return Number.isInteger(n) && Math.abs(n) <= 2147483647 ? n : null;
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

module.exports = { toInt, handleError };
