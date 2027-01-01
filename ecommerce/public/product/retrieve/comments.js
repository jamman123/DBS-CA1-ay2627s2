// Single product view: product details, its reviews, and the nested comment
// thread under each review. Access rules and validation are enforced by the
// database functions; their error messages are shown here.

const MAX_INDENT = 6;
let detailProductId = null;

const currentMemberId = () => Number(localStorage.getItem("memberId"));

async function initProductDetail(productId) {
  detailProductId = productId;
  document.getElementById("listView").classList.add("hidden");
  const container = document.getElementById("productDetail");
  container.classList.remove("hidden");
  container.addEventListener("click", handleClick);
  await loadProductDetail();
}

async function loadProductDetail() {
  const container = document.getElementById("productDetail");
  const { ok, data } = await api("GET", `/api/product/retrieve/${encodeURIComponent(detailProductId)}`);
  if (!ok) {
    container.innerHTML = `<a class="back-link" href="/product/retrieve/">← All products</a>`;
    showMessage(data.message || "Could not load the product.", "error");
    return;
  }

  const p = data.product;
  const threads = await Promise.all(data.reviews.map((r) => fetchComments(r.reviewId)));

  container.innerHTML = `
    <a class="back-link" href="/product/retrieve/">← All products</a>
    <div class="detail-card">
      <h2>${escapeHtml(p.name)}</h2>
      <p>${escapeHtml(p.description || "No description available.")}</p>
      <p class="detail-price">S$${parseFloat(p.unitPrice).toFixed(2)}</p>
    </div>
    <h3 class="reviews-heading">Reviews (${data.reviews.length})</h3>
    ${data.reviews.length === 0 ? '<p class="no-comments">No reviews yet.</p>' : ""}
    ${data.reviews.map((r, i) => renderReview(r, threads[i])).join("")}`;
}

async function fetchComments(reviewId) {
  const { ok, data } = await api("GET", `/api/comment/retrieve/${reviewId}`);
  return ok ? data.comments : [];
}

function renderReview(review, comments) {
  const isAuthor = review.memberId === currentMemberId();
  return `
    <div class="review-block" data-review="${review.reviewId}">
      <div class="review-head">
        <strong>${escapeHtml(review.username)}</strong>
        <span class="review-stars">${stars(review.rating)}</span>
        <span class="review-date">${formatDate(review.createdAt)}${review.updatedAt ? " · edited" : ""}</span>
      </div>
      <div class="review-body">${escapeHtml(review.reviewText)}</div>
      <div class="thread">${renderThread(review.reviewId, comments)}</div>
      ${isAuthor
        ? '<p class="no-comments">This is your review. You can reply to other members\' comments.</p>'
        : `<div class="comment-form">
             <textarea id="commentText-${review.reviewId}" maxlength="500" placeholder="Add a comment..."></textarea>
             <button class="btn-small" data-action="comment" data-review="${review.reviewId}">Comment</button>
           </div>`}
    </div>`;
}

function renderThread(reviewId, comments) {
  return comments.map((c) => `
    <div class="comment" style="margin-left:${Math.min(c.depth, MAX_INDENT) * 24}px">
      <div class="comment-head">
        <strong>${escapeHtml(c.username)}</strong>
        <span class="review-date">${formatDate(c.createdAt)}</span>
      </div>
      <div class="review-body">${escapeHtml(c.commentText)}</div>
      <div class="comment-actions">
        <button class="link-btn" data-action="show-reply" data-comment="${c.commentId}">Reply</button>
        ${c.memberId === currentMemberId()
          ? `<button class="link-btn danger" data-action="delete" data-comment="${c.commentId}">Delete</button>`
          : ""}
      </div>
      <div class="comment-form hidden" id="replyForm-${c.commentId}">
        <textarea id="replyText-${c.commentId}" maxlength="500" placeholder="Write a reply..."></textarea>
        <button class="btn-small" data-action="reply" data-review="${reviewId}" data-comment="${c.commentId}">Post reply</button>
      </div>
    </div>`).join("");
}

function handleClick(event) {
  const button = event.target.closest("button[data-action]");
  if (!button) return;
  const { action, review, comment } = button.dataset;

  if (action === "comment") createComment(review);
  if (action === "reply") createComment(review, comment);
  if (action === "show-reply") {
    document.getElementById(`replyForm-${comment}`).classList.toggle("hidden");
  }
  if (action === "delete") {
    // two clicks: the first one asks for confirmation
    if (button.dataset.confirm) {
      deleteComment(comment);
    } else {
      button.dataset.confirm = "yes";
      button.textContent = "Confirm delete (removes replies too)";
    }
  }
}

// POST /api/comment/create (parentCommentId is set only for replies)
async function createComment(reviewId, parentCommentId) {
  const inputId = parentCommentId ? `replyText-${parentCommentId}` : `commentText-${reviewId}`;
  const { ok, data } = await api("POST", "/api/comment/create", {
    reviewId,
    parentCommentId: parentCommentId || null,
    commentText: document.getElementById(inputId).value,
  });
  if (ok) await loadProductDetail();
  showMessage(data.message || "Could not post the comment.", ok ? "success" : "error");
}

// DELETE /api/comment/delete
async function deleteComment(commentId) {
  const { ok, data } = await api("DELETE", "/api/comment/delete", { commentId });
  if (ok) await loadProductDetail();
  showMessage(data.message || "Could not delete the comment.", ok ? "success" : "error");
}
