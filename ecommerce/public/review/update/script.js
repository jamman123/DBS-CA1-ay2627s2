// Update review page: loads the review chosen on My Reviews (?id=) and submits
// to PUT /api/review/update. The update_review function does the validation.

let reviewId = null;

document.addEventListener("DOMContentLoaded", async () => {
    if (!requireLogin()) return;

    reviewId = new URLSearchParams(window.location.search).get("id");
    const textArea = document.getElementById("reviewText");
    textArea.addEventListener("input", () => {
        document.getElementById("charCount").textContent = textArea.value.length;
    });
    document.getElementById("reviewForm").addEventListener("submit", submitUpdate);

    const { ok, data } = await api("GET", "/api/review/retrieve/all");
    if (!ok) {
        showMessage(data.message || "Could not load the review.", "error");
        return;
    }
    const review = data.reviews.find((r) => String(r.reviewId) === String(reviewId));
    if (!review) {
        document.getElementById("productName").textContent = "";
        showMessage("Review not found. It may have been deleted, or it is not yours.", "error");
        return;
    }

    document.getElementById("productName").textContent = review.productName;
    setSelectedRating(review.rating);
    textArea.value = review.reviewText;
    document.getElementById("charCount").textContent = review.reviewText.length;
    document.getElementById("reviewForm").classList.remove("hidden");
});

async function submitUpdate(event) {
    event.preventDefault();
    const button = document.getElementById("submitBtn");
    button.disabled = true;

    const { ok, data } = await api("PUT", "/api/review/update", {
        reviewId,
        rating: getSelectedRating(),
        reviewText: document.getElementById("reviewText").value,
    });

    if (ok) {
        showMessage(data.message + " Redirecting to your reviews...", "success");
        setTimeout(() => { window.location.href = "/review/retrieve/all"; }, 1200);
    } else {
        showMessage(data.message || "Could not update the review.", "error");
        button.disabled = false;
    }
}
