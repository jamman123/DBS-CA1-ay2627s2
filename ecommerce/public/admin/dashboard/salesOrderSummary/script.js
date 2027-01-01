// Admin sales order summary. The page only collects the options and displays
// the result: filtering, grouping, aggregation and sorting are all done by the
// get_sale_order_summary database function.

let lastResult = { columns: [], rows: [] };

const money = (v) => (v === null || v === undefined ? "–" : `S$${Number(v).toFixed(2)}`);
const date = (v) => (v ? new Date(v).toLocaleDateString("en-SG", { day: "2-digit", month: "short", year: "numeric" }) : "–");
const genderName = (v) => (v === "M" ? "Male" : v === "F" ? "Female" : v);

// column = [heading, value for screen, value for CSV (optional)]
const col = (title, key, show, raw) => ({
  title,
  show: (r) => (show ? show(r[key]) : r[key] ?? "–"),
  raw: (r) => (raw ? raw(r[key]) : r[key] ?? ""),
});

const moneyCol = (title, key) => col(title, key, money, (v) => (v === null ? "" : Number(v).toFixed(2)));
const totals = (amountTitle) => [
  col("Units", "quantity"),
  moneyCol(amountTitle, "totalAmount"),
  col("Orders", "orderCount"),
  col("Customers", "customerCount"),
  moneyCol("Avg Order Value", "avgOrderValue"),
];

const COLUMNS = {
  none: [
    col("Order ID", "orderId"),
    col("Order Date", "orderDatetime", date, (v) => (v ? date(v) : "")),
    col("Customer Name", "customerName"),
    col("Gender", "gender", genderName, genderName),
    col("Product Name", "productName"),
    col("Category", "productType"),
    col("Qty", "quantity"),
    moneyCol("Unit Price", "unitPrice"),
    moneyCol("Total Amount", "totalAmount"),
    col("Status", "status"),
  ],
  product: [col("Product", "groupLabel"), col("Category", "productType"), moneyCol("Unit Price", "unitPrice"), ...totals("Revenue")],
  category: [col("Category", "groupLabel"), ...totals("Revenue")],
  member: [
    col("Member", "groupLabel"),
    col("Gender", "gender", genderName, genderName),
    col("Age Group", "ageGroup"),
    ...totals("Total Spending").filter((c) => c.title !== "Customers"),
  ],
  gender: [col("Gender", "groupLabel"), ...totals("Total Spending")],
  age_group: [col("Age Group", "groupLabel"), ...totals("Total Spending")],
  status: [col("Status", "groupLabel"), ...totals("Amount")],
  month: [col("Month", "groupLabel"), ...totals("Revenue")],
};

document.addEventListener("DOMContentLoaded", () => {
  const token = localStorage.getItem("token");
  const role = localStorage.getItem("role");

  // Redirect non-admins away (the API also checks the role)
  if (!token || parseInt(role) !== 1) {
    window.location.href = "/auth/login";
    return;
  }

  document.getElementById("navUsername").textContent = localStorage.getItem("username") || "Admin";
  loadSummary();
});

async function loadSummary() {
  const value = (id) => document.getElementById(id).value;
  const groupBy = value("groupBy");
  const options = {
    startDate: value("startDate"),
    endDate: value("endDate"),
    productType: value("productCategory"),
    gender: value("genderFilter"),
    status: value("statusFilter"),
    ageGroup: value("ageGroup"),
    groupBy,
    sortBy: value("sortBy"),
    sortDir: value("sortDir"),
    limit: value("limitRows"),
  };
  const params = new URLSearchParams();
  Object.entries(options).forEach(([k, v]) => { if (v) params.append(k, v); });

  const msgEl = document.getElementById("message");
  msgEl.className = "message hidden";

  try {
    const res = await fetch(`/api/admin/dashboard/salesOrderSummary?${params}`, {
      headers: { Authorization: `Bearer ${localStorage.getItem("token")}` },
    });
    const data = await res.json();
    if (res.status === 401 || res.status === 403) {
      logout();
    } else if (data.success) {
      lastResult = { columns: COLUMNS[groupBy], rows: data.data };
      renderTable(data.data);
      updateStatCards(data.data);
    } else {
      clearTable();
      showMessage(msgEl, data.message || "Failed to load data.", "error");
    }
  } catch (err) {
    clearTable();
    showMessage(msgEl, "Server error. Please try again.", "error");
  }
}

function escapeHtml(value) {
  return String(value ?? "")
    .replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;").replace(/'/g, "&#39;");
}

function renderTable(rows) {
  const { columns } = lastResult;
  document.getElementById("summaryTableHead").innerHTML =
    `<tr>${columns.map((c) => `<th>${c.title}</th>`).join("")}</tr>`;
  document.getElementById("resultCount").textContent =
    `${rows.length} record${rows.length !== 1 ? "s" : ""} found`;

  document.getElementById("summaryTableBody").innerHTML = rows.length === 0
    ? `<tr><td colspan="${columns.length}" class="table-placeholder">No records match your filters.</td></tr>`
    : rows.map((row) => `<tr>${columns.map((c) => `<td>${escapeHtml(c.show(row))}</td>`).join("")}</tr>`).join("");
}

// The totals are calculated by the database function and repeated on each row.
function updateStatCards(rows) {
  const first = rows[0] || {};
  document.getElementById("statTotalOrders").textContent = first.summaryOrders ?? 0;
  document.getElementById("statTotalRevenue").textContent = money(first.summaryRevenue ?? 0);
  document.getElementById("statTotalCustomers").textContent = first.summaryCustomers ?? 0;
  document.getElementById("statAvgOrder").textContent = money(first.summaryAvgOrder ?? 0);
}

function clearTable() {
  lastResult = { columns: [], rows: [] };
  document.getElementById("resultCount").textContent = "No data loaded";
  document.getElementById("summaryTableBody").innerHTML = `
    <tr>
      <td colspan="10" class="table-placeholder">
        <div class="placeholder-content">
          <div class="placeholder-icon">📊</div>
          <p>Use the filters above and click <strong>Search</strong> to load data.</p>
        </div>
      </td>
    </tr>`;
  ["statTotalOrders", "statTotalRevenue", "statTotalCustomers", "statAvgOrder"]
    .forEach((id) => { document.getElementById(id).textContent = "–"; });
}

function resetFilters() {
  ["startDate", "endDate", "productCategory", "sortBy", "sortDir", "genderFilter", "statusFilter", "ageGroup", "limitRows"]
    .forEach((id) => { document.getElementById(id).value = ""; });
  document.getElementById("groupBy").value = "none";
  document.getElementById("message").className = "message hidden";
  loadSummary();
}

function buildCSV({ columns, rows }) {
  const cell = (v) => {
    let s = String(v);
    // stop spreadsheets from treating text as a formula
    if (/^[=+\-@]/.test(s)) s = `'${s}`;
    return `"${s.replace(/"/g, '""')}"`;
  };
  return [columns.map((c) => cell(c.title)), ...rows.map((r) => columns.map((c) => cell(c.raw(r))))]
    .map((line) => line.join(","))
    .join("\r\n");
}

function exportCSV() {
  if (lastResult.rows.length === 0) {
    showMessage(document.getElementById("message"), "No data to export. Please search first.", "error");
    return;
  }
  // BOM so Excel reads the file as UTF-8
  const blob = new Blob(["\ufeff" + buildCSV(lastResult)], { type: "text/csv;charset=utf-8" });
  const link = document.createElement("a");
  link.href = URL.createObjectURL(blob);
  link.download = "sales_order_summary.csv";
  link.click();
  URL.revokeObjectURL(link.href);
}

function showMessage(el, msg, type) {
  el.textContent = msg;
  el.className = `message ${type}`;
}

function logout() {
  localStorage.clear();
  window.location.href = "/auth/login";
}
