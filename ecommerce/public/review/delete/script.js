// Delete review page: shows the review chosen on My Reviews (?id=), asks for
// confirmation, then calls DELETE /api/review/delete. The delete_review
// function removes the review and (by cascade) all of its comments.

let reviewId = null;

document.addEventListener("DOMContentLoaded", async () => {
    if (!requireLogin()) return;

    reviewId = new URLSearchParams(window.location.search).get("id");
    document.getElementById("deleteBtn").addEventListener("click", confirmDelete);

    const { ok, data } = await api("GET", "/api/review/retrieve/all");
    if (!ok) {
        showMessage(data.message || "Could not load the review.", "error");
        return;
    }
    const review = data.reviews.find((r) => String(r.reviewId) === String(reviewId));
    if (!review) {
        showMessage("Review not found. It may already be deleted, or it is not yours.", "error");
        return;
    }

    const comments = Number(review.commentCount);
    document.getElementById("reviewPreview").innerHTML = `
        <div class="review-card">
            <div class="review-top">
                <div class="review-product">${escapeHtml(review.productName)}</div>
                <div class="review-stars">${stars(review.rating)}</div>
            </div>
            <div class="review-meta">Posted ${formatDate(review.createdAt)}</div>
            <div class="review-text">${escapeHtml(review.reviewText)}</div>
        </div>`;
    document.getElementById("warningText").textContent = comments > 0
        ? `This will permanently delete the review and its ${comments} comment${comments !== 1 ? "s" : ""} (including replies). This cannot be undone.`
        : "This will permanently delete the review. This cannot be undone.";
    document.getElementById("confirmBox").classList.remove("hidden");
});

async function confirmDelete() {
    const button = document.getElementById("deleteBtn");
    button.disabled = true;

    const { ok, data } = await api("DELETE", "/api/review/delete", { reviewId });

    if (ok) {
        document.getElementById("confirmBox").classList.add("hidden");
        document.getElementById("reviewPreview").innerHTML = "";
        showMessage(data.message + " Redirecting to your reviews...", "success");
        setTimeout(() => { window.location.href = "/review/retrieve/all"; }, 1200);
    } else {
        showMessage(data.message || "Could not delete the review.", "error");
        button.disabled = false;
    }
}
