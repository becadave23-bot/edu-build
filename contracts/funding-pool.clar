;; EduBuild Funding Pool Contract
;; Manages STX contributions, withdrawals, and refunds for educational projects

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u200))
(define-constant ERR_PROJECT_NOT_FOUND (err u201))
(define-constant ERR_INSUFFICIENT_FUNDS (err u202))
(define-constant ERR_INVALID_AMOUNT (err u203))
(define-constant ERR_PROJECT_NOT_ACTIVE (err u204))
(define-constant ERR_PROJECT_EXPIRED (err u205))
(define-constant ERR_ALREADY_REFUNDED (err u206))
(define-constant ERR_REFUND_NOT_AVAILABLE (err u207))
(define-constant ERR_CONTRIBUTION_NOT_FOUND (err u208))
(define-constant ERR_WITHDRAWAL_LIMIT_EXCEEDED (err u209))

;; Minimum contribution amount (0.1 STX)
(define-constant MIN_CONTRIBUTION u100000)

;; Data Variables
(define-data-var total-contributions uint u0)
(define-data-var total-refunded uint u0)
(define-data-var total-withdrawn uint u0)
(define-data-var next-contribution-id uint u1)

;; Data Maps
(define-map contributions
  { contribution-id: uint }
  {
    contributor: principal,
    project-id: uint,
    amount: uint,
    timestamp: uint,
    refunded: bool,
    refund-timestamp: (optional uint)
  }
)

(define-map project-contributions
  { project-id: uint }
  {
    total-raised: uint,
    contributor-count: uint,
    last-contribution: uint,
    withdrawals-made: uint
  }
)

(define-map contributor-totals
  { contributor: principal, project-id: uint }
  {
    total-contributed: uint,
    contribution-count: uint,
    refunded-amount: uint
  }
)

(define-map project-withdrawals
  { project-id: uint, withdrawal-id: uint }
  {
    amount: uint,
    timestamp: uint,
    milestone-id: (optional uint),
    description: (string-utf8 200)
  }
)

;; Project status tracking (simplified without cross-contract calls)
(define-map project-status
  { project-id: uint }
  {
    active: bool,
    creator: principal,
    funding-goal: uint,
    deadline: uint
  }
)

;; Helper functions for project creation by authorized entities
(define-public (register-project 
    (project-id uint) 
    (creator principal) 
    (funding-goal uint) 
    (deadline uint)
  )
  (begin
    ;; Only contract owner can register projects
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    
    (map-set project-status
      { project-id: project-id }
      {
        active: true,
        creator: creator,
        funding-goal: funding-goal,
        deadline: deadline
      }
    )
    (ok true)
  )
)

(define-private (is-project-active (project-id uint))
  (default-to false (get active (map-get? project-status { project-id: project-id })))
)

(define-private (is-project-expired (project-id uint))
  (match (map-get? project-status { project-id: project-id })
    status (> stacks-block-height (get deadline status))
    true
  )
)

(define-private (get-project-funding-goal (project-id uint))
  (match (map-get? project-status { project-id: project-id })
    status (some (get funding-goal status))
    none
  )
)

(define-private (is-project-creator (project-id uint) (user principal))
  (match (map-get? project-status { project-id: project-id })
    status (is-eq user (get creator status))
    false
  )
)

;; Contribution Functions
(define-public (contribute-to-project (project-id uint) (amount uint))
  (let (
    (contribution-id (var-get next-contribution-id))
    (current-contributions (default-to 
      { total-raised: u0, contributor-count: u0, last-contribution: u0, withdrawals-made: u0 } 
      (map-get? project-contributions { project-id: project-id })
    ))
    (contributor-info (default-to
      { total-contributed: u0, contribution-count: u0, refunded-amount: u0 }
      (map-get? contributor-totals { contributor: tx-sender, project-id: project-id })
    ))
  )
    ;; Validate inputs
    (asserts! (>= amount MIN_CONTRIBUTION) ERR_INVALID_AMOUNT)
    (asserts! (is-project-active project-id) ERR_PROJECT_NOT_ACTIVE)
    
    ;; Transfer STX to contract
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; Record contribution
    (map-set contributions
      { contribution-id: contribution-id }
      {
        contributor: tx-sender,
        project-id: project-id,
        amount: amount,
        timestamp: stacks-block-height,
        refunded: false,
        refund-timestamp: none
      }
    )
    
    ;; Update project contributions
    (let (
      (new-total (+ (get total-raised current-contributions) amount))
      (is-new-contributor (is-eq (get contribution-count contributor-info) u0))
    )
      (map-set project-contributions
        { project-id: project-id }
        {
          total-raised: new-total,
          contributor-count: (if is-new-contributor 
                              (+ (get contributor-count current-contributions) u1)
                              (get contributor-count current-contributions)),
          last-contribution: stacks-block-height,
          withdrawals-made: (get withdrawals-made current-contributions)
        }
      )
      
      ;; Update contributor totals
      (map-set contributor-totals
        { contributor: tx-sender, project-id: project-id }
        {
          total-contributed: (+ (get total-contributed contributor-info) amount),
          contribution-count: (+ (get contribution-count contributor-info) u1),
          refunded-amount: (get refunded-amount contributor-info)
        }
      )
      
      ;; Project funding updated locally (simplified approach)
      
      ;; Update global counters
      (var-set total-contributions (+ (var-get total-contributions) amount))
      (var-set next-contribution-id (+ contribution-id u1))
    )
    
    (ok contribution-id)
  )
)

;; Withdrawal Functions
(define-public (withdraw-funds (project-id uint) (amount uint) (description (string-utf8 200)))
  (let (
    (project-status-info (unwrap! (map-get? project-status { project-id: project-id }) ERR_PROJECT_NOT_FOUND))
    (project-contributions-info (unwrap! (map-get? project-contributions { project-id: project-id }) ERR_PROJECT_NOT_FOUND))
    (available-funds (get total-raised project-contributions-info))
    (withdrawal-id (get withdrawals-made project-contributions-info))
  )
    ;; Validate withdrawal
    (asserts! (is-project-creator project-id tx-sender) ERR_NOT_AUTHORIZED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (<= amount available-funds) ERR_INSUFFICIENT_FUNDS)
    (asserts! (is-project-active project-id) ERR_PROJECT_NOT_ACTIVE)
    (asserts! (not (is-project-expired project-id)) ERR_PROJECT_EXPIRED)
    
    ;; Simple withdrawal limit - can withdraw up to 80% of raised funds
    (let (
      (max-withdrawal (/ (* available-funds u80) u100))
    )
      (asserts! (<= (+ amount (get withdrawals-made project-contributions-info)) max-withdrawal) ERR_WITHDRAWAL_LIMIT_EXCEEDED)
    )
    
    ;; Transfer funds to project creator
    (try! (as-contract (stx-transfer? amount tx-sender (get creator project-status-info))))
    
    ;; Record withdrawal
    (map-set project-withdrawals
      { project-id: project-id, withdrawal-id: withdrawal-id }
      {
        amount: amount,
        timestamp: stacks-block-height,
        milestone-id: none,
        description: description
      }
    )
    
    ;; Update project contributions
    (map-set project-contributions
      { project-id: project-id }
      (merge project-contributions-info {
        withdrawals-made: (+ (get withdrawals-made project-contributions-info) amount)
      })
    )
    
    ;; Update global counter
    (var-set total-withdrawn (+ (var-get total-withdrawn) amount))
    
    (ok withdrawal-id)
  )
)

;; Refund Functions
(define-public (request-refund (project-id uint))
  (let (
    (contributor-info (unwrap! (map-get? contributor-totals { contributor: tx-sender, project-id: project-id }) ERR_CONTRIBUTION_NOT_FOUND))
    (project-contributions-info (default-to 
      { total-raised: u0, contributor-count: u0, last-contribution: u0, withdrawals-made: u0 } 
      (map-get? project-contributions { project-id: project-id })
    ))
  )
    ;; Check if refund is available (project must be expired or inactive)
    (asserts! (or
      (is-project-expired project-id)
      (not (is-project-active project-id))
    ) ERR_REFUND_NOT_AVAILABLE)
    
    ;; Calculate refundable amount
    (let (
      (total-contributed (get total-contributed contributor-info))
      (already-refunded (get refunded-amount contributor-info))
      (refundable-amount (- total-contributed already-refunded))
      (available-in-pool (- (get total-raised project-contributions-info) (get withdrawals-made project-contributions-info)))
      (actual-refund (if (<= refundable-amount available-in-pool) refundable-amount available-in-pool))
    )
      (asserts! (> actual-refund u0) ERR_INSUFFICIENT_FUNDS)
      
      ;; Transfer refund to contributor
      (try! (as-contract (stx-transfer? actual-refund tx-sender tx-sender)))
      
      ;; Update contributor info
      (map-set contributor-totals
        { contributor: tx-sender, project-id: project-id }
        (merge contributor-info {
          refunded-amount: (+ already-refunded actual-refund)
        })
      )
      
      ;; Update global counter
      (var-set total-refunded (+ (var-get total-refunded) actual-refund))
      
      (ok actual-refund)
    )
  )
)

;; Emergency refund for all contributors (admin only)
(define-public (emergency-refund-project (project-id uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    ;; This would require iterating through all contributors
    ;; In a real implementation, this might be handled differently
    (ok true)
  )
)

;; Read-only functions
(define-read-only (get-contribution-info (contribution-id uint))
  (map-get? contributions { contribution-id: contribution-id })
)

(define-read-only (get-project-contribution-stats (project-id uint))
  (map-get? project-contributions { project-id: project-id })
)

(define-read-only (get-contributor-stats (contributor principal) (project-id uint))
  (map-get? contributor-totals { contributor: contributor, project-id: project-id })
)

(define-read-only (get-withdrawal-info (project-id uint) (withdrawal-id uint))
  (map-get? project-withdrawals { project-id: project-id, withdrawal-id: withdrawal-id })
)

(define-read-only (get-total-contributions)
  (var-get total-contributions)
)

(define-read-only (get-total-refunded)
  (var-get total-refunded)
)

(define-read-only (get-total-withdrawn)
  (var-get total-withdrawn)
)

(define-read-only (get-contract-balance)
  (stx-get-balance (as-contract tx-sender))
)

(define-read-only (calculate-refundable-amount (contributor principal) (project-id uint))
  (match (map-get? contributor-totals { contributor: contributor, project-id: project-id })
    contributor-info (let (
      (total-contributed (get total-contributed contributor-info))
      (already-refunded (get refunded-amount contributor-info))
    )
      (- total-contributed already-refunded)
    )
    u0
  )
)

(define-read-only (is-refund-eligible (project-id uint))
  (or
    (is-project-expired project-id)
    (not (is-project-active project-id))
  )
)

(define-read-only (get-project-funding-summary (project-id uint))
  (let (
    (contributions-info (map-get? project-contributions { project-id: project-id }))
    (project-status-info (map-get? project-status { project-id: project-id }))
  )
    (match contributions-info
      info (match project-status-info
        status (some {
          total-raised: (get total-raised info),
          funding-goal: (get funding-goal status),
          progress-percentage: (if (> (get funding-goal status) u0)
                                (/ (* (get total-raised info) u100) (get funding-goal status))
                                u0),
          contributor-count: (get contributor-count info),
          withdrawals-made: (get withdrawals-made info),
          available-for-withdrawal: (- (get total-raised info) (get withdrawals-made info)),
          project-active: (get active status)
        })
        none
      )
      none
    )
  )
)

;; title: funding-pool
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

