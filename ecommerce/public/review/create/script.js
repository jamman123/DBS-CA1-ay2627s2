// Create review page: loads products, then submits to POST /api/review/create.
// All validation is done by the create_review database function; its error
// message is shown here as-is.

document.addEventListener("DOMContentLoaded", async () => {
    if (!requireLogin()) return;

    const textArea = document.getElementById("reviewText");
    textArea.addEventListener("input", () => {
        document.getElementById("charCount").textContent = textArea.value.length;
    });

    document.getElementById("reviewForm").addEventListener("submit", submitReview);
    await loadProducts();
});

async function loadProducts() {
    const select = document.getElementById("productId");
    const { ok, data } = await api("GET", "/api/product/retrieve/all");
    if (!ok) {
        select.innerHTML = '<option value="">Could not load products</option>';
        showMessage(data.message || "Could not load products.", "error");
        return;
    }
    select.innerHTML = '<option value="">-- Select a product --</option>' +
        data.products.map((p) => `<option value="${p.id}">${escapeHtml(p.name)}</option>`).join("");

    // product chosen on the products page
    const preselected = localStorage.getItem("selectedProductId");
    if (preselected) {
        select.value = preselected;
        localStorage.removeItem("selectedProductId");
        localStorage.removeItem("selectedProductName");
    }
}

async function submitReview(event) {
    event.preventDefault();
    const button = document.getElementById("submitBtn");
    button.disabled = true;

    const { ok, data } = await api("POST", "/api/review/create", {
        productId: document.getElementById("productId").value,
        rating: getSelectedRating(),
        reviewText: document.getElementById("reviewText").value,
    });

    if (ok) {
        showMessage(data.message + " Redirecting to your reviews...", "success");
        setTimeout(() => { window.location.href = "/review/retrieve/all"; }, 1200);
    } else {
        showMessage(data.message || "Could not create the review.", "error");
        button.disabled = false;
    }
}
