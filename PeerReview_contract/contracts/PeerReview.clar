;; title: PeerReview
;; version: 1.0.0
;; summary: Peer-review governance for decentralized academic validation
;; description: Token-staked reviewer participation and paper acceptance voting with oracle verification

;; traits
;;

;; token definitions
(define-fungible-token review-token)

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-insufficient-stake (err u103))
(define-constant err-not-reviewer (err u104))
(define-constant err-already-voted (err u105))
(define-constant err-voting-closed (err u106))
(define-constant err-voting-open (err u107))
(define-constant err-unauthorized (err u108))
(define-constant err-invalid-status (err u109))
(define-constant err-oracle-only (err u110))
(define-constant err-self-review (err u111))
(define-constant err-transfer-failed (err u112))

;; Minimum stake required to become a reviewer (in tokens)
(define-constant min-reviewer-stake u1000)
;; Minimum reviewers required for paper validation
(define-constant min-reviewers-for-acceptance u3)
;; Voting period in blocks (approximately 7 days at 10 min/block)
(define-constant voting-period u1008)
;; Acceptance threshold (percentage of yes votes needed)
(define-constant acceptance-threshold u66)

;; Paper status constants
(define-constant status-submitted u0)
(define-constant status-under-review u1)
(define-constant status-accepted u2)
(define-constant status-rejected u3)
(define-constant status-oracle-verified u4)

;; data vars
(define-data-var paper-nonce uint u0)
(define-data-var oracle-address principal contract-owner)
(define-data-var total-staked uint u0)

;; data maps

;; Reviewer registry - stores staked reviewers
(define-map reviewers
  principal
  {
    stake: uint,
    reviews-completed: uint,
    reputation-score: uint,
    registered-at: uint,
    is-active: bool
  }
)

;; Paper submissions
(define-map papers
  uint
  {
    author: principal,
    ipfs-hash: (string-ascii 64),
    title: (string-ascii 256),
    submitted-at: uint,
    voting-ends-at: uint,
    status: uint,
    yes-votes: uint,
    no-votes: uint,
    total-stake-voted: uint,
    oracle-verified: bool
  }
)

;; Track which reviewers voted on which papers
(define-map paper-votes
  { paper-id: uint, reviewer: principal }
  { vote: bool, stake-weight: uint, voted-at: uint }
)

;; Paper review assignments
(define-map paper-reviewers
  { paper-id: uint, reviewer: principal }
  { assigned: bool, review-submitted: bool, review-hash: (string-ascii 64) }
)

;; Count of assigned reviewers per paper
(define-map paper-reviewer-count
  uint
  uint
)

;; public functions

;; Mint initial tokens (owner only) - for bootstrapping the system
(define-public (mint-tokens (recipient principal) (amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ft-mint? review-token amount recipient)
  )
)

;; Register as a reviewer by staking tokens
(define-public (register-reviewer (stake-amount uint))
  (let
    (
      (current-balance (ft-get-balance review-token tx-sender))
    )
    (asserts! (>= stake-amount min-reviewer-stake) err-insufficient-stake)
    (asserts! (>= current-balance stake-amount) err-insufficient-stake)
    (asserts! (is-none (map-get? reviewers tx-sender)) err-already-exists)

    ;; Transfer stake to contract
    (try! (ft-transfer? review-token stake-amount tx-sender (as-contract tx-sender)))

    ;; Register reviewer
    (map-set reviewers tx-sender {
      stake: stake-amount,
      reviews-completed: u0,
      reputation-score: u100,
      registered-at: stacks-block-height,
      is-active: true
    })

    (var-set total-staked (+ (var-get total-staked) stake-amount))
    (ok true)
  )
)

;; Increase reviewer stake
(define-public (increase-stake (additional-amount uint))
  (let
    (
      (reviewer-data (unwrap! (map-get? reviewers tx-sender) err-not-reviewer))
      (current-balance (ft-get-balance review-token tx-sender))
    )
    (asserts! (>= current-balance additional-amount) err-insufficient-stake)

    (try! (ft-transfer? review-token additional-amount tx-sender (as-contract tx-sender)))

    (map-set reviewers tx-sender (merge reviewer-data {
      stake: (+ (get stake reviewer-data) additional-amount)
    }))

    (var-set total-staked (+ (var-get total-staked) additional-amount))
    (ok true)
  )
)

;; Withdraw from reviewer stake (must maintain minimum)
(define-public (withdraw-stake (amount uint))
  (let
    (
      (reviewer-data (unwrap! (map-get? reviewers tx-sender) err-not-reviewer))
      (current-stake (get stake reviewer-data))
      (new-stake (- current-stake amount))
    )
    (asserts! (>= new-stake min-reviewer-stake) err-insufficient-stake)

    (try! (as-contract (ft-transfer? review-token amount tx-sender tx-sender)))

    (map-set reviewers tx-sender (merge reviewer-data {
      stake: new-stake
    }))

    (var-set total-staked (- (var-get total-staked) amount))
    (ok true)
  )
)

;; Submit a paper for review
(define-public (submit-paper (ipfs-hash (string-ascii 64)) (title (string-ascii 256)))
  (let
    (
      (paper-id (var-get paper-nonce))
    )
    (map-set papers paper-id {
      author: tx-sender,
      ipfs-hash: ipfs-hash,
      title: title,
      submitted-at: stacks-block-height,
      voting-ends-at: (+ stacks-block-height voting-period),
      status: status-submitted,
      yes-votes: u0,
      no-votes: u0,
      total-stake-voted: u0,
      oracle-verified: false
    })

    (map-set paper-reviewer-count paper-id u0)
    (var-set paper-nonce (+ paper-id u1))
    (ok paper-id)
  )
)

;; Assign self as reviewer to a paper
(define-public (assign-reviewer (paper-id uint))
  (let
    (
      (paper (unwrap! (map-get? papers paper-id) err-not-found))
      (reviewer-data (unwrap! (map-get? reviewers tx-sender) err-not-reviewer))
      (current-count (default-to u0 (map-get? paper-reviewer-count paper-id)))
    )
    ;; Cannot review own paper
    (asserts! (not (is-eq (get author paper) tx-sender)) err-self-review)
    ;; Must be active reviewer
    (asserts! (get is-active reviewer-data) err-not-reviewer)
    ;; Paper must be in submitted or under-review status
    (asserts! (or (is-eq (get status paper) status-submitted)
                  (is-eq (get status paper) status-under-review)) err-invalid-status)
    ;; Not already assigned
    (asserts! (is-none (map-get? paper-reviewers { paper-id: paper-id, reviewer: tx-sender })) err-already-exists)

    ;; Assign reviewer
    (map-set paper-reviewers { paper-id: paper-id, reviewer: tx-sender } {
      assigned: true,
      review-submitted: false,
      review-hash: ""
    })

    ;; Update paper status to under-review if first reviewer
    (if (is-eq (get status paper) status-submitted)
      (map-set papers paper-id (merge paper { status: status-under-review }))
      true
    )

    (map-set paper-reviewer-count paper-id (+ current-count u1))
    (ok true)
  )
)

;; Submit review for assigned paper
(define-public (submit-review (paper-id uint) (review-hash (string-ascii 64)))
  (let
    (
      (paper (unwrap! (map-get? papers paper-id) err-not-found))
      (assignment (unwrap! (map-get? paper-reviewers { paper-id: paper-id, reviewer: tx-sender }) err-unauthorized))
      (reviewer-data (unwrap! (map-get? reviewers tx-sender) err-not-reviewer))
    )
    ;; Must be assigned
    (asserts! (get assigned assignment) err-unauthorized)
    ;; Review not already submitted
    (asserts! (not (get review-submitted assignment)) err-already-exists)
    ;; Voting must still be open
    (asserts! (<= stacks-block-height (get voting-ends-at paper)) err-voting-closed)

    ;; Update assignment
    (map-set paper-reviewers { paper-id: paper-id, reviewer: tx-sender } {
      assigned: true,
      review-submitted: true,
      review-hash: review-hash
    })

    ;; Update reviewer stats
    (map-set reviewers tx-sender (merge reviewer-data {
      reviews-completed: (+ (get reviews-completed reviewer-data) u1)
    }))

    (ok true)
  )
)

;; Vote on paper acceptance (stake-weighted voting)
(define-public (vote-on-paper (paper-id uint) (accept bool))
  (let
    (
      (paper (unwrap! (map-get? papers paper-id) err-not-found))
      (reviewer-data (unwrap! (map-get? reviewers tx-sender) err-not-reviewer))
      (assignment (unwrap! (map-get? paper-reviewers { paper-id: paper-id, reviewer: tx-sender }) err-unauthorized))
      (stake-weight (get stake reviewer-data))
    )
    ;; Must have submitted review
    (asserts! (get review-submitted assignment) err-unauthorized)
    ;; Cannot vote twice
    (asserts! (is-none (map-get? paper-votes { paper-id: paper-id, reviewer: tx-sender })) err-already-voted)
    ;; Voting must be open
    (asserts! (<= stacks-block-height (get voting-ends-at paper)) err-voting-closed)
    ;; Paper must be under review
    (asserts! (is-eq (get status paper) status-under-review) err-invalid-status)

    ;; Record vote
    (map-set paper-votes { paper-id: paper-id, reviewer: tx-sender } {
      vote: accept,
      stake-weight: stake-weight,
      voted-at: stacks-block-height
    })

    ;; Update paper vote counts
    (map-set papers paper-id (merge paper {
      yes-votes: (if accept (+ (get yes-votes paper) stake-weight) (get yes-votes paper)),
      no-votes: (if (not accept) (+ (get no-votes paper) stake-weight) (get no-votes paper)),
      total-stake-voted: (+ (get total-stake-voted paper) stake-weight)
    }))

    (ok true)
  )
)

;; Finalize paper status after voting period
(define-public (finalize-paper (paper-id uint))
  (let
    (
      (paper (unwrap! (map-get? papers paper-id) err-not-found))
      (reviewer-count (default-to u0 (map-get? paper-reviewer-count paper-id)))
      (yes-votes (get yes-votes paper))
      (total-votes (get total-stake-voted paper))
      (approval-percentage (if (> total-votes u0) (/ (* yes-votes u100) total-votes) u0))
    )
    ;; Voting period must be over
    (asserts! (> stacks-block-height (get voting-ends-at paper)) err-voting-open)
    ;; Paper must be under review
    (asserts! (is-eq (get status paper) status-under-review) err-invalid-status)

    ;; Determine final status
    (if (and (>= reviewer-count min-reviewers-for-acceptance) (>= approval-percentage acceptance-threshold))
      (map-set papers paper-id (merge paper { status: status-accepted }))
      (map-set papers paper-id (merge paper { status: status-rejected }))
    )

    (ok true)
  )
)

;; Oracle verification of accepted paper
(define-public (oracle-verify-paper (paper-id uint))
  (let
    (
      (paper (unwrap! (map-get? papers paper-id) err-not-found))
    )
    ;; Only oracle can verify
    (asserts! (is-eq tx-sender (var-get oracle-address)) err-oracle-only)
    ;; Paper must be accepted
    (asserts! (is-eq (get status paper) status-accepted) err-invalid-status)

    (map-set papers paper-id (merge paper {
      status: status-oracle-verified,
      oracle-verified: true
    }))

    (ok true)
  )
)

;; Set oracle address (owner only)
(define-public (set-oracle (new-oracle principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set oracle-address new-oracle)
    (ok true)
  )
)

;; Deactivate reviewer status
(define-public (deactivate-reviewer)
  (let
    (
      (reviewer-data (unwrap! (map-get? reviewers tx-sender) err-not-reviewer))
    )
    (map-set reviewers tx-sender (merge reviewer-data {
      is-active: false
    }))
    (ok true)
  )
)

;; Reactivate reviewer status
(define-public (reactivate-reviewer)
  (let
    (
      (reviewer-data (unwrap! (map-get? reviewers tx-sender) err-not-reviewer))
    )
    (asserts! (>= (get stake reviewer-data) min-reviewer-stake) err-insufficient-stake)
    (map-set reviewers tx-sender (merge reviewer-data {
      is-active: true
    }))
    (ok true)
  )
)

;; read only functions

;; Get paper details
(define-read-only (get-paper (paper-id uint))
  (map-get? papers paper-id)
)

;; Get reviewer details
(define-read-only (get-reviewer (reviewer principal))
  (map-get? reviewers reviewer)
)

;; Get vote details
(define-read-only (get-vote (paper-id uint) (reviewer principal))
  (map-get? paper-votes { paper-id: paper-id, reviewer: reviewer })
)

;; Get paper assignment
(define-read-only (get-paper-assignment (paper-id uint) (reviewer principal))
  (map-get? paper-reviewers { paper-id: paper-id, reviewer: reviewer })
)

;; Get total papers submitted
(define-read-only (get-paper-count)
  (var-get paper-nonce)
)

;; Get reviewer count for paper
(define-read-only (get-paper-reviewer-count (paper-id uint))
  (default-to u0 (map-get? paper-reviewer-count paper-id))
)

;; Get total staked tokens
(define-read-only (get-total-staked)
  (var-get total-staked)
)

;; Get oracle address
(define-read-only (get-oracle)
  (var-get oracle-address)
)

;; Check if voting is open for a paper
(define-read-only (is-voting-open (paper-id uint))
  (match (map-get? papers paper-id)
    paper (<= stacks-block-height (get voting-ends-at paper))
    false
  )
)

;; Get token balance
(define-read-only (get-balance (account principal))
  (ft-get-balance review-token account)
)

;; Calculate approval percentage for a paper
(define-read-only (get-approval-percentage (paper-id uint))
  (match (map-get? papers paper-id)
    paper (let
      (
        (total-votes (get total-stake-voted paper))
      )
      (if (> total-votes u0)
        (/ (* (get yes-votes paper) u100) total-votes)
        u0
      )
    )
    u0
  )
)

;; Check if paper meets acceptance criteria
(define-read-only (meets-acceptance-criteria (paper-id uint))
  (match (map-get? papers paper-id)
    paper (let
      (
        (reviewer-count (default-to u0 (map-get? paper-reviewer-count paper-id)))
        (approval (get-approval-percentage paper-id))
      )
      (and (>= reviewer-count min-reviewers-for-acceptance) (>= approval acceptance-threshold))
    )
    false
  )
)

;; private functions
;;
