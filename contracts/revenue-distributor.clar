;; revenue-distributor
;; Revenue distribution and royalty management for IP investment fund

;; Constants for error codes
(define-constant err-owner-only (err u600))
(define-constant err-not-authorized (err u601))
(define-constant err-invalid-amount (err u602))
(define-constant err-distribution-not-found (err u603))
(define-constant err-already-claimed (err u604))
(define-constant err-claim-period-ended (err u605))
(define-constant err-no-tokens (err u606))
(define-constant err-insufficient-balance (err u607))
(define-constant err-asset-not-found (err u608))
(define-constant err-invalid-schedule (err u609))
(define-constant err-distribution-active (err u610))

;; Contract owner
(define-data-var contract-owner principal tx-sender)

;; IP fund token contract reference
(define-data-var token-contract principal .ip-fund-token)

;; Distribution status types
(define-constant status-pending u0)
(define-constant status-active u1)
(define-constant status-completed u2)
(define-constant status-cancelled u3)

;; Revenue source types
(define-constant source-licensing u0)
(define-constant source-royalty u1)
(define-constant source-sale u2)
(define-constant source-dividend u3)
(define-constant source-other u4)

;; Revenue distributions registry
(define-map revenue-distributions
  { distribution-id: uint }
  {
    asset-id: uint,
    revenue-source: uint,
    source-description: (string-ascii 256),
    total-amount: uint,
    distributed-amount: uint,
    remaining-amount: uint,
    distribution-rate: uint, ;; per token
    eligible-token-supply: uint,
    claim-period-start: uint,
    claim-period-end: uint,
    status: uint,
    creator: principal,
    creation-block: uint,
    completion-block: (optional uint)
  }
)

;; Individual claim records
(define-map distribution-claims
  { distribution-id: uint, holder: principal }
  {
    token-balance: uint,
    claim-amount: uint,
    claimed: bool,
    claim-block: (optional uint)
  }
)

;; Asset revenue tracking
(define-map asset-revenue
  { asset-id: uint }
  {
    total-revenue: uint,
    total-distributed: uint,
    lifetime-distributions: uint,
    last-distribution-block: uint,
    revenue-per-token: uint
  }
)

;; Holder revenue tracking
(define-map holder-revenue
  { holder: principal }
  {
    total-earned: uint,
    total-claimed: uint,
    distributions-participated: uint,
    last-claim-block: uint
  }
)

;; Revenue payment schedules (for recurring distributions)
(define-map payment-schedules
  { schedule-id: uint }
  {
    asset-id: uint,
    schedule-type: (string-ascii 32), ;; "monthly", "quarterly", "annual"
    payment-amount: uint,
    next-payment-block: uint,
    payment-interval: uint, ;; blocks between payments
    total-payments: uint,
    completed-payments: uint,
    is-active: bool,
    creator: principal,
    creation-block: uint
  }
)

;; Revenue audit logs
(define-map revenue-logs
  { log-id: uint }
  {
    asset-id: uint,
    log-type: (string-ascii 32), ;; "revenue_received", "distribution_created", "claim_processed"
    amount: uint,
    description: (string-ascii 256),
    related-distribution: (optional uint),
    timestamp: uint,
    block-height: uint,
    operator: principal
  }
)

;; Counters
(define-data-var distribution-counter uint u0)
(define-data-var schedule-counter uint u0)
(define-data-var log-counter uint u0)

;; Global statistics
(define-data-var total-revenue-received uint u0)
(define-data-var total-revenue-distributed uint u0)
(define-data-var total-distributions uint u0)
(define-data-var total-active-schedules uint u0)

;; Distribution parameters
(define-data-var default-claim-period uint u8640) ;; ~6 days
(define-data-var minimum-distribution-amount uint u1000)
(define-data-var distribution-fee uint u25) ;; 0.25%

;; Public function to record revenue received
(define-public (record-revenue (asset-id uint) (amount uint) (source uint) (description (string-ascii 256)))
  (let
    (
      (caller tx-sender)
      (log-id (+ (var-get log-counter) u1))
      (current-asset-revenue (default-to 
        { total-revenue: u0, total-distributed: u0, lifetime-distributions: u0, last-distribution-block: u0, revenue-per-token: u0 }
        (map-get? asset-revenue { asset-id: asset-id })))
    )
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (<= source u4) (err u611))
    
    ;; Update asset revenue tracking
    (map-set asset-revenue
      { asset-id: asset-id }
      (merge current-asset-revenue {
        total-revenue: (+ (get total-revenue current-asset-revenue) amount)
      })
    )
    
    ;; Log revenue receipt
    (map-set revenue-logs
      { log-id: log-id }
      {
        asset-id: asset-id,
        log-type: "revenue_received",
        amount: amount,
        description: description,
        related-distribution: none,
        timestamp: burn-block-height,
        block-height: block-height,
        operator: caller
      }
    )
    
    (var-set log-counter log-id)
    (var-set total-revenue-received (+ (var-get total-revenue-received) amount))
    
    (ok log-id)
  )
)

;; Public function to create revenue distribution
(define-public (create-distribution (asset-id uint) (total-amount uint) (revenue-source uint) (source-description (string-ascii 256)) (claim-period-blocks uint))
  (let
    (
      (caller tx-sender)
      (distribution-id (+ (var-get distribution-counter) u1))
      ;; For simplicity, we'll use a fixed token supply - in a real implementation this would query the token contract
      (eligible-supply u1000000) ;; This should be fetched from token contract
      (distribution-rate (/ total-amount eligible-supply))
      (claim-end-block (+ block-height (if (> claim-period-blocks u0) claim-period-blocks (var-get default-claim-period))))
      (log-id (+ (var-get log-counter) u1))
    )
    (asserts! (> total-amount (var-get minimum-distribution-amount)) err-invalid-amount)
    (asserts! (<= revenue-source u4) (err u612))
    
    ;; Create distribution
    (map-set revenue-distributions
      { distribution-id: distribution-id }
      {
        asset-id: asset-id,
        revenue-source: revenue-source,
        source-description: source-description,
        total-amount: total-amount,
        distributed-amount: u0,
        remaining-amount: total-amount,
        distribution-rate: distribution-rate,
        eligible-token-supply: eligible-supply,
        claim-period-start: block-height,
        claim-period-end: claim-end-block,
        status: status-active,
        creator: caller,
        creation-block: block-height,
        completion-block: none
      }
    )
    
    ;; Log distribution creation
    (map-set revenue-logs
      { log-id: log-id }
      {
        asset-id: asset-id,
        log-type: "distribution_created",
        amount: total-amount,
        description: source-description,
        related-distribution: (some distribution-id),
        timestamp: burn-block-height,
        block-height: block-height,
        operator: caller
      }
    )
    
    (var-set distribution-counter distribution-id)
    (var-set log-counter log-id)
    (var-set total-distributions (+ (var-get total-distributions) u1))
    
    (ok distribution-id)
  )
)

;; Public function to claim revenue distribution
(define-public (claim-distribution (distribution-id uint))
  (let
    (
      (caller tx-sender)
      (dist-info (unwrap! (map-get? revenue-distributions { distribution-id: distribution-id }) err-distribution-not-found))
      (existing-claim (map-get? distribution-claims { distribution-id: distribution-id, holder: caller }))
      ;; For simplicity, using fixed token balance - should query from token contract
      (holder-token-balance u1000) ;; This should be fetched from token contract: (get balance (get-token-balance asset-id caller))
      (claim-amount (* holder-token-balance (get distribution-rate dist-info)))
      (log-id (+ (var-get log-counter) u1))
    )
    (asserts! (is-eq (get status dist-info) status-active) (err u613))
    (asserts! (<= block-height (get claim-period-end dist-info)) err-claim-period-ended)
    (asserts! (is-none existing-claim) err-already-claimed)
    (asserts! (> holder-token-balance u0) err-no-tokens)
    (asserts! (>= (get remaining-amount dist-info) claim-amount) err-insufficient-balance)
    
    ;; Record claim
    (map-set distribution-claims
      { distribution-id: distribution-id, holder: caller }
      {
        token-balance: holder-token-balance,
        claim-amount: claim-amount,
        claimed: true,
        claim-block: (some block-height)
      }
    )
    
    ;; Update distribution totals
    (map-set revenue-distributions
      { distribution-id: distribution-id }
      (merge dist-info {
        distributed-amount: (+ (get distributed-amount dist-info) claim-amount),
        remaining-amount: (- (get remaining-amount dist-info) claim-amount)
      })
    )
    
    ;; Update holder revenue tracking
    (let
      (
        (holder-stats (default-to 
          { total-earned: u0, total-claimed: u0, distributions-participated: u0, last-claim-block: u0 }
          (map-get? holder-revenue { holder: caller })))
      )
      (map-set holder-revenue
        { holder: caller }
        {
          total-earned: (+ (get total-earned holder-stats) claim-amount),
          total-claimed: (+ (get total-claimed holder-stats) claim-amount),
          distributions-participated: (+ (get distributions-participated holder-stats) u1),
          last-claim-block: block-height
        }
      )
    )
    
    ;; Update asset revenue tracking
    (let
      (
        (asset-stats (default-to 
          { total-revenue: u0, total-distributed: u0, lifetime-distributions: u0, last-distribution-block: u0, revenue-per-token: u0 }
          (map-get? asset-revenue { asset-id: (get asset-id dist-info) })))
      )
      (map-set asset-revenue
        { asset-id: (get asset-id dist-info) }
        (merge asset-stats {
          total-distributed: (+ (get total-distributed asset-stats) claim-amount),
          last-distribution-block: block-height
        })
      )
    )
    
    ;; Log claim
    (map-set revenue-logs
      { log-id: log-id }
      {
        asset-id: (get asset-id dist-info),
        log-type: "claim_processed",
        amount: claim-amount,
        description: "Revenue distribution claimed",
        related-distribution: (some distribution-id),
        timestamp: burn-block-height,
        block-height: block-height,
        operator: caller
      }
    )
    
    (var-set log-counter log-id)
    (var-set total-revenue-distributed (+ (var-get total-revenue-distributed) claim-amount))
    
    (ok claim-amount)
  )
)

;; Public function to create payment schedule
(define-public (create-payment-schedule (asset-id uint) (schedule-type (string-ascii 32)) (payment-amount uint) (payment-interval uint) (total-payments uint))
  (let
    (
      (caller tx-sender)
      (schedule-id (+ (var-get schedule-counter) u1))
      (next-payment (+ block-height payment-interval))
    )
    (asserts! (> payment-amount u0) err-invalid-amount)
    (asserts! (> payment-interval u0) err-invalid-schedule)
    (asserts! (> total-payments u0) err-invalid-schedule)
    
    (map-set payment-schedules
      { schedule-id: schedule-id }
      {
        asset-id: asset-id,
        schedule-type: schedule-type,
        payment-amount: payment-amount,
        next-payment-block: next-payment,
        payment-interval: payment-interval,
        total-payments: total-payments,
        completed-payments: u0,
        is-active: true,
        creator: caller,
        creation-block: block-height
      }
    )
    
    (var-set schedule-counter schedule-id)
    (var-set total-active-schedules (+ (var-get total-active-schedules) u1))
    
    (ok schedule-id)
  )
)

;; Public function to process scheduled payment
(define-public (process-scheduled-payment (schedule-id uint))
  (let
    (
      (caller tx-sender)
      (schedule-info (unwrap! (map-get? payment-schedules { schedule-id: schedule-id }) (err u614)))
    )
    (asserts! (get is-active schedule-info) (err u615))
    (asserts! (>= block-height (get next-payment-block schedule-info)) (err u616))
    (asserts! (< (get completed-payments schedule-info) (get total-payments schedule-info)) (err u617))
    
    ;; Create distribution for this payment
    (let
      (
        (distribution-result (try! (create-distribution 
          (get asset-id schedule-info)
          (get payment-amount schedule-info)
          source-dividend
          "Scheduled dividend payment"
          u0)))
      )
      ;; Update schedule
      (map-set payment-schedules
        { schedule-id: schedule-id }
        (merge schedule-info {
          next-payment-block: (+ (get next-payment-block schedule-info) (get payment-interval schedule-info)),
          completed-payments: (+ (get completed-payments schedule-info) u1),
          is-active: (< (+ (get completed-payments schedule-info) u1) (get total-payments schedule-info))
        })
      )
      
      ;; Update active schedules count if completed
      (if (not (< (+ (get completed-payments schedule-info) u1) (get total-payments schedule-info)))
        (var-set total-active-schedules (- (var-get total-active-schedules) u1))
        true
      )
      
      (ok distribution-result)
    )
  )
)

;; Public function to finalize distribution
(define-public (finalize-distribution (distribution-id uint))
  (let
    (
      (caller tx-sender)
      (dist-info (unwrap! (map-get? revenue-distributions { distribution-id: distribution-id }) err-distribution-not-found))
    )
    (asserts! (is-eq caller (get creator dist-info)) err-not-authorized)
    (asserts! (is-eq (get status dist-info) status-active) (err u618))
    (asserts! (or (> block-height (get claim-period-end dist-info)) (is-eq (get remaining-amount dist-info) u0)) (err u619))
    
    ;; Update distribution status
    (map-set revenue-distributions
      { distribution-id: distribution-id }
      (merge dist-info {
        status: status-completed,
        completion-block: (some block-height)
      })
    )
    
    (ok true)
  )
)

;; Read-only function to get distribution info
(define-read-only (get-distribution (distribution-id uint))
  (map-get? revenue-distributions { distribution-id: distribution-id })
)

;; Read-only function to get claim info
(define-read-only (get-claim (distribution-id uint) (holder principal))
  (map-get? distribution-claims { distribution-id: distribution-id, holder: holder })
)

;; Read-only function to get asset revenue stats
(define-read-only (get-asset-revenue (asset-id uint))
  (default-to 
    { total-revenue: u0, total-distributed: u0, lifetime-distributions: u0, last-distribution-block: u0, revenue-per-token: u0 }
    (map-get? asset-revenue { asset-id: asset-id }))
)

;; Read-only function to get holder revenue stats
(define-read-only (get-holder-revenue (holder principal))
  (default-to 
    { total-earned: u0, total-claimed: u0, distributions-participated: u0, last-claim-block: u0 }
    (map-get? holder-revenue { holder: holder }))
)

;; Read-only function to get payment schedule
(define-read-only (get-payment-schedule (schedule-id uint))
  (map-get? payment-schedules { schedule-id: schedule-id })
)

;; Read-only function to get revenue log
(define-read-only (get-revenue-log (log-id uint))
  (map-get? revenue-logs { log-id: log-id })
)

;; Read-only function to get contract statistics
(define-read-only (get-contract-stats)
  {
    total-revenue-received: (var-get total-revenue-received),
    total-revenue-distributed: (var-get total-revenue-distributed),
    total-distributions: (var-get total-distributions),
    total-active-schedules: (var-get total-active-schedules),
    distribution-counter: (var-get distribution-counter),
    schedule-counter: (var-get schedule-counter),
    log-counter: (var-get log-counter)
  }
)

;; Read-only function to calculate claimable amount for holder
(define-read-only (get-claimable-amount (distribution-id uint) (holder principal))
  (match (map-get? revenue-distributions { distribution-id: distribution-id })
    dist-info 
      (let
        (
          (existing-claim (map-get? distribution-claims { distribution-id: distribution-id, holder: holder }))
          ;; For simplicity using fixed balance - should query token contract
          (holder-balance u1000)
          (claimable (* holder-balance (get distribution-rate dist-info)))
        )
        (if (and (is-none existing-claim) (<= block-height (get claim-period-end dist-info)))
          (some claimable)
          none
        )
      )
    none
  )
)

;; Admin function to set distribution parameters
(define-public (set-distribution-params (default-claim-blocks uint) (min-distribution uint) (fee-rate uint))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) err-owner-only)
    (asserts! (<= fee-rate u1000) (err u620)) ;; Max 10%
    (var-set default-claim-period default-claim-blocks)
    (var-set minimum-distribution-amount min-distribution)
    (var-set distribution-fee fee-rate)
    (ok true)
  )
)

;; Admin function to set token contract
(define-public (set-token-contract (new-contract principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) err-owner-only)
    (var-set token-contract new-contract)
    (ok new-contract)
  )
)

;; Admin function to update contract owner
(define-public (set-contract-owner (new-owner principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) err-owner-only)
    (var-set contract-owner new-owner)
    (ok new-owner)
  )
)
