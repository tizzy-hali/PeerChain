;; title: PeerChain
;; version: 1.0.0
;; summary: Peer review protocol with cryptographic validation
;; description: A decentralized peer review system that enables submission of research papers,
;; assignment of reviewers, and cryptographic validation of reviews with reputation tracking

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-UNAUTHORIZED (err u102))
(define-constant ERR-ALREADY-EXISTS (err u103))
(define-constant ERR-INVALID-STATUS (err u104))
(define-constant ERR-ALREADY-REVIEWED (err u105))
(define-constant ERR-INVALID-PARAMS (err u106))

;; Review status constants
(define-constant STATUS-PENDING u1)
(define-constant STATUS-UNDER-REVIEW u2)
(define-constant STATUS-REVIEWED u3)
(define-constant STATUS-ACCEPTED u4)
(define-constant STATUS-REJECTED u5)

;; Data Variables
(define-data-var submission-counter uint u0)
(define-data-var review-counter uint u0)
(define-data-var min-reviewers uint u3)

;; Data Maps

;; Submission storage - maps submission ID to submission details
(define-map submissions
    { submission-id: uint }
    {
        author: principal,
        title: (string-ascii 256),
        content-hash: (buff 32),  ;; SHA256 hash of the paper content
        timestamp: uint,
        status: uint,
        reviewer-count: uint,
        approval-count: uint
    }
)

;; Review storage - maps review ID to review details
(define-map reviews
    { review-id: uint }
    {
        submission-id: uint,
        reviewer: principal,
        review-hash: (buff 32),  ;; SHA256 hash of the review content
        signature: (buff 65),     ;; Cryptographic signature
        score: uint,              ;; Score out of 100
        approved: bool,
        timestamp: uint
    }
)

;; Track which reviewers have reviewed which submissions
(define-map reviewer-submissions
    { submission-id: uint, reviewer: principal }
    { review-id: uint, reviewed: bool }
)

;; Reviewer reputation tracking
(define-map reviewer-reputation
    { reviewer: principal }
    { total-reviews: uint, avg-score: uint, verified: bool }
)

;; Authorized reviewers (only verified reviewers can review)
(define-map authorized-reviewers
    { reviewer: principal }
    { authorized: bool, specialization: (string-ascii 64) }
)

;; Public Functions

;; Submit a new paper for peer review
(define-public (submit-paper (title (string-ascii 256)) (content-hash (buff 32)))
    (let
        (
            (submission-id (+ (var-get submission-counter) u1))
        )
        (asserts! (> (len title) u0) ERR-INVALID-PARAMS)
        (asserts! (is-eq (len content-hash) u32) ERR-INVALID-PARAMS)

        (map-set submissions
            { submission-id: submission-id }
            {
                author: tx-sender,
                title: title,
                content-hash: content-hash,
                timestamp: stacks-block-height,
                status: STATUS-PENDING,
                reviewer-count: u0,
                approval-count: u0
            }
        )
        (var-set submission-counter submission-id)
        (ok submission-id)
    )
)

;; Authorize a reviewer (only contract owner can do this)
(define-public (authorize-reviewer (reviewer principal) (specialization (string-ascii 64)))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (asserts! (> (len specialization) u0) ERR-INVALID-PARAMS)

        (map-set authorized-reviewers
            { reviewer: reviewer }
            { authorized: true, specialization: specialization }
        )

        ;; Initialize reputation if not exists
        (if (is-none (map-get? reviewer-reputation { reviewer: reviewer }))
            (map-set reviewer-reputation
                { reviewer: reviewer }
                { total-reviews: u0, avg-score: u0, verified: true }
            )
            true
        )
        (ok true)
    )
)

;; Submit a review for a paper
(define-public (submit-review
    (submission-id uint)
    (review-hash (buff 32))
    (signature (buff 65))
    (score uint)
    (approved bool))
    (let
        (
            (submission (unwrap! (map-get? submissions { submission-id: submission-id }) ERR-NOT-FOUND))
            (reviewer-auth (unwrap! (map-get? authorized-reviewers { reviewer: tx-sender }) ERR-UNAUTHORIZED))
            (existing-review (map-get? reviewer-submissions { submission-id: submission-id, reviewer: tx-sender }))
            (review-id (+ (var-get review-counter) u1))
            (current-status (get status submission))
        )
        ;; Validations
        (asserts! (get authorized reviewer-auth) ERR-UNAUTHORIZED)
        (asserts! (is-none existing-review) ERR-ALREADY-REVIEWED)
        (asserts! (not (is-eq (get author submission) tx-sender)) ERR-UNAUTHORIZED)
        (asserts! (is-eq (len review-hash) u32) ERR-INVALID-PARAMS)
        (asserts! (is-eq (len signature) u65) ERR-INVALID-PARAMS)
        (asserts! (<= score u100) ERR-INVALID-PARAMS)
        (asserts! (or (is-eq current-status STATUS-PENDING)
                     (is-eq current-status STATUS-UNDER-REVIEW)) ERR-INVALID-STATUS)

        ;; Store review
        (map-set reviews
            { review-id: review-id }
            {
                submission-id: submission-id,
                reviewer: tx-sender,
                review-hash: review-hash,
                signature: signature,
                score: score,
                approved: approved,
                timestamp: stacks-block-height
            }
        )

        ;; Mark reviewer as having reviewed this submission
        (map-set reviewer-submissions
            { submission-id: submission-id, reviewer: tx-sender }
            { review-id: review-id, reviewed: true }
        )

        ;; Update submission
        (let
            (
                (new-reviewer-count (+ (get reviewer-count submission) u1))
                (new-approval-count (if approved
                    (+ (get approval-count submission) u1)
                    (get approval-count submission)))
            )
            (map-set submissions
                { submission-id: submission-id }
                (merge submission {
                    status: STATUS-UNDER-REVIEW,
                    reviewer-count: new-reviewer-count,
                    approval-count: new-approval-count
                })
            )

            ;; Update reviewer reputation
            (update-reviewer-reputation tx-sender score)

            ;; Check if minimum reviews reached and finalize if needed
            (if (>= new-reviewer-count (var-get min-reviewers))
                (try! (finalize-submission submission-id))
                u0
            )
        )

        (var-set review-counter review-id)
        (ok review-id)
    )
)

;; Finalize submission status based on reviews
(define-public (finalize-submission (submission-id uint))
    (let
        (
            (submission (unwrap! (map-get? submissions { submission-id: submission-id }) ERR-NOT-FOUND))
            (reviewer-count (get reviewer-count submission))
            (approval-count (get approval-count submission))
            (min-reviews (var-get min-reviewers))
        )
        ;; Only finalize if minimum reviews reached
        (asserts! (>= reviewer-count min-reviews) ERR-INVALID-STATUS)
        (asserts! (or (is-eq (get status submission) STATUS-UNDER-REVIEW)
                     (is-eq (get status submission) STATUS-PENDING)) ERR-INVALID-STATUS)

        ;; Determine final status based on approval ratio
        (let
            (
                (approval-ratio (* approval-count u100))
                (final-status (if (>= approval-ratio (* reviewer-count u50))
                    STATUS-ACCEPTED
                    STATUS-REJECTED))
            )
            (map-set submissions
                { submission-id: submission-id }
                (merge submission { status: final-status })
            )
            (ok final-status)
        )
    )
)

;; Update minimum required reviewers (owner only)
(define-public (set-min-reviewers (new-min uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (asserts! (> new-min u0) ERR-INVALID-PARAMS)
        (var-set min-reviewers new-min)
        (ok true)
    )
)

;; Read-only functions

;; Get submission details
(define-read-only (get-submission (submission-id uint))
    (ok (unwrap! (map-get? submissions { submission-id: submission-id }) ERR-NOT-FOUND))
)

;; Get review details
(define-read-only (get-review (review-id uint))
    (ok (unwrap! (map-get? reviews { review-id: review-id }) ERR-NOT-FOUND))
)

;; Check if a reviewer has reviewed a submission
(define-read-only (has-reviewed (submission-id uint) (reviewer principal))
    (ok (is-some (map-get? reviewer-submissions { submission-id: submission-id, reviewer: reviewer })))
)

;; Get reviewer reputation
(define-read-only (get-reviewer-reputation (reviewer principal))
    (ok (unwrap! (map-get? reviewer-reputation { reviewer: reviewer }) ERR-NOT-FOUND))
)

;; Check if reviewer is authorized
(define-read-only (is-authorized-reviewer (reviewer principal))
    (match (map-get? authorized-reviewers { reviewer: reviewer })
        auth-data (ok (get authorized auth-data))
        (ok false)
    )
)

;; Get total submissions count
(define-read-only (get-submission-count)
    (ok (var-get submission-counter))
)

;; Get total reviews count
(define-read-only (get-review-count)
    (ok (var-get review-counter))
)

;; Get minimum reviewers requirement
(define-read-only (get-min-reviewers)
    (ok (var-get min-reviewers))
)

;; Verify review signature authenticity
(define-read-only (verify-review-signature (review-id uint) (public-key (buff 33)))
    (match (map-get? reviews { review-id: review-id })
        review-data
            (let
                (
                    (review-hash (get review-hash review-data))
                    (signature (get signature review-data))
                )
                (ok (secp256k1-verify review-hash signature public-key))
            )
        ERR-NOT-FOUND
    )
)

;; Private functions

;; Update reviewer reputation based on review score
(define-private (update-reviewer-reputation (reviewer principal) (score uint))
    (match (map-get? reviewer-reputation { reviewer: reviewer })
        rep-data
            (let
                (
                    (total (get total-reviews rep-data))
                    (current-avg (get avg-score rep-data))
                    (new-total (+ total u1))
                    ;; Calculate new average: ((old-avg * old-count) + new-score) / new-count
                    (new-avg (/ (+ (* current-avg total) score) new-total))
                )
                (map-set reviewer-reputation
                    { reviewer: reviewer }
                    {
                        total-reviews: new-total,
                        avg-score: new-avg,
                        verified: (get verified rep-data)
                    }
                )
                true
            )
        ;; Initialize if doesn't exist
        (begin
            (map-set reviewer-reputation
                { reviewer: reviewer }
                { total-reviews: u1, avg-score: score, verified: false }
            )
            true
        )
    )
)
