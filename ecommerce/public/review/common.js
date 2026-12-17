// Shared helpers for the review pages.

function requireLogin() {
  const token = localStorage.getItem("token");
  if (!token) {
    window.location.href = "/auth/login";
    return null;
  }
  const el = document.getElementById("navUsername");
  if (el) el.textContent = localStorage.getItem("username") || "User";
  return token;
}

function logout() {
  localStorage.clear();
  window.location.href = "/auth/login";
}

// Call the API with the stored token. Always resolves to {ok, data}.
async function api(method, url, body) {
  const token = localStorage.getItem("token");
  const options = { method, headers: { Authorization: `Bearer ${token}` } };
  if (body !== undefined) {
    options.headers["Content-Type"] = "application/json";
    options.body = JSON.stringify(body);
  }
  try {
    const res = await fetch(url, options);
    const data = await res.json();
    // an expired or invalid token sends the member back to login
    if (res.status === 401 || res.status === 403) {
      localStorage.clear();
      window.location.href = "/auth/login";
    }
    return { ok: res.ok && data.success, data };
  } catch (err) {
    return { ok: false, data: { message: "Could not reach the server. Please try again." } };
  }
}

function showMessage(text, type) {
  const el = document.getElementById("message");
  if (!el) return;
  el.textContent = text;
  el.className = `message ${type}`;
  window.scrollTo({ top: 0, behavior: "smooth" });
}

function escapeHtml(value) {
  return String(value === null || value === undefined ? "" : value)
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;");
}

function stars(rating) {
  const n = Number(rating) || 0;
  return "★".repeat(n) + "☆".repeat(Math.max(0, 5 - n));
}

function formatDate(value) {
  if (!value) return "";
  return new Date(value).toLocaleString("en-SG", { dateStyle: "medium", timeStyle: "short" });
}

// Star picker: turns the radio group into a clickable 1-5 selector.
function getSelectedRating() {
  const checked = document.querySelector('input[name="rating"]:checked');
  return checked ? checked.value : null;
}

function setSelectedRating(value) {
  const input = document.querySelector(`input[name="rating"][value="${value}"]`);
  if (input) input.checked = true;
}
