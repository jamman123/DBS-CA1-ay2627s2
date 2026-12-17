// My Reviews page: loads the member's reviews from GET /api/review/retrieve/all.

document.addEventListener("DOMContentLoaded", async () => {
    if (!requireLogin()) return;

    const { ok, data } = await api("GET", "/api/review/retrieve/all");
    if (!ok) {
        document.getElementById("reviewCount").textContent = "";
        showMessage(data.message || "Could not load your reviews.", "error");
        return;
    }
    renderReviews(data.reviews);
});

function renderReviews(reviews) {
    const countEl = document.getElementById("reviewCount");
    const list = document.getElementById("reviewList");

    if (reviews.length === 0) {
        countEl.textContent = "";
        list.innerHTML = `
            <div class="empty">
                <div class="icon">📝</div>
                <h3>You have not written any reviews yet</h3>
                <p style="margin:10px 0 18px">Review a product from one of your completed orders.</p>
                <a href="/review/create" class="btn btn-primary">Write a Review</a>
            </div>`;
        return;
    }

    countEl.textContent = `You have written ${reviews.length} review${reviews.length !== 1 ? "s" : ""}`;
    list.innerHTML = reviews.map((r) => {
        const edited = r.updatedAt ? ` · edited ${formatDate(r.updatedAt)}` : "";
        const comments = Number(r.commentCount);
        return `
        <div class="review-card">
            <div class="review-top">
                <div class="review-product">${escapeHtml(r.productName)}</div>
                <div class="review-stars" title="${r.rating} out of 5">${stars(r.rating)}</div>
            </div>
            <div class="review-meta">Posted ${formatDate(r.createdAt)}${edited}</div>
            <div class="review-text">${escapeHtml(r.reviewText)}</div>
            <div class="review-actions">
                <a class="btn btn-primary" href="/review/update?id=${r.reviewId}">Update</a>
                <a class="btn btn-danger" href="/review/delete?id=${r.reviewId}">Delete</a>
                <span class="comment-badge">💬 ${comments} comment${comments !== 1 ? "s" : ""}</span>
            </div>
        </div>`;
    }).join("");
}
