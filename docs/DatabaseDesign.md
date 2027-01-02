# Database Design: Review and Comment

![ERD](ERD.png)

## ERD (new entities: review, comment)

```mermaid
erDiagram
    member_role ||--o{ member : "has"
    member ||--o{ sale_order : "places"
    sale_order ||--|{ sale_order_item : "contains"
    product ||--o{ sale_order_item : "ordered in"
    member ||--o{ review : "writes"
    product ||--o{ review : "reviewed in"
    review ||--o{ comment : "has"
    member ||--o{ comment : "writes"
    comment ||--o{ comment : "replied by (parent_comment_id)"

    review {
        int id PK
        int member_id FK
        int product_id FK
        smallint rating "1-5"
        text review_text
        timestamp created_at
        timestamp updated_at
    }
    comment {
        int id PK
        int review_id FK
        int parent_comment_id FK "NULL = top-level"
        int member_id FK
        text comment_text
        timestamp created_at
    }
```

## Entities, attributes and constraints

### review
| Attribute | Type | Constraint |
|---|---|---|
| id | SERIAL | PK |
| member_id | INTEGER | NOT NULL, FK member(id) |
| product_id | INTEGER | NOT NULL, FK product(id) |
| rating | SMALLINT | NOT NULL, CHECK 1 to 5 |
| review_text | TEXT | NOT NULL, CHECK not blank |
| created_at | TIMESTAMP | NOT NULL, default NOW() |
| updated_at | TIMESTAMP | NULL until edited |

UNIQUE (member_id, product_id): one review per member per product.

### comment
| Attribute | Type | Constraint |
|---|---|---|
| id | SERIAL | PK |
| review_id | INTEGER | NOT NULL, FK review(id) ON DELETE CASCADE |
| parent_comment_id | INTEGER | NULL = top-level comment, else a reply |
| member_id | INTEGER | NOT NULL, FK member(id) |
| comment_text | TEXT | NOT NULL, CHECK not blank |
| created_at | TIMESTAMP | NOT NULL, default NOW() |

- UNIQUE (id, review_id) plus FK (parent_comment_id, review_id) to comment(id, review_id) ON DELETE CASCADE.
  A reply must belong to the same review as its parent, enforced by the database itself.
- Self-reference gives unlimited nesting depth with no extra table.

## Assumptions and reasoning

1. **One review per member per product.** A member may order a product many times, but the review is about the product, so one review is kept. Enforced by UNIQUE (member_id, product_id).
2. **Eligibility is not stored.** "Ordered in a COMPLETED order" is checked inside `create_review` against sale_order and sale_order_item. A stored flag would go stale if an order status changed.
3. **review keeps member_id and product_id directly** rather than linking to sale_order_item. This keeps retrieving a product's reviews a simple join.
4. **Comments form a tree** via parent_comment_id. Normalised: no repeated review data in replies; the same-review rule is a composite FK.
5. **Cascade deletes.** Deleting a review deletes all its comments. Deleting a comment deletes its replies, so no orphaned replies remain. Done with ON DELETE CASCADE.
6. **Rating 1 to 5** and non-blank text are CHECK constraints.
7. **Rules needing business logic** (review author may not post a top-level comment but may reply; only the owner edits or deletes a review; only the author deletes a comment) live in the stored procedures, because they depend on the calling member.
8. Existing 5 tables are unchanged.
9. **Replies.** Any member may reply to any comment on the review, including the review author (who may only reply, never write a top-level comment). A reply must be on the same review as its parent.
10. **Deleting a comment** deletes its whole reply subtree (cascade). Only the comment author may delete it.
11. **get_comments** returns the thread flattened in display order using a recursive query, with a depth value for indenting.
12. **Dashboard figures.** Order items store no price, so amounts use the current product.unit_price. Cancelled orders are excluded from grouped figures and totals unless filtered for (grouping by status still shows them). Age groups use the member's age today. Orders with no items do not appear.
