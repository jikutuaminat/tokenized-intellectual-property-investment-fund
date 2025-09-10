;; ip-fund-token
;; Tokenized intellectual property investment fund contract

;; Constants for error codes
(define-constant err-owner-only (err u500))
(define-constant err-not-authorized (err u501))
(define-constant err-asset-not-found (err u502))
(define-constant err-insufficient-tokens (err u503))
(define-constant err-invalid-amount (err u504))
(define-constant err-asset-already-exists (err u505))
(define-constant err-voting-not-active (err u506))
(define-constant err-already-voted (err u507))
(define-constant err-invalid-proposal (err u508))
(define-constant err-transfer-failed (err u509))

;; Contract owner
(define-data-var contract-owner principal tx-sender)

;; IP asset types
(define-constant asset-patent u0)
(define-constant asset-copyright u1)
(define-constant asset-trademark u2)
(define-constant asset-trade-secret u3)

;; Proposal status
(define-constant proposal-pending u0)
(define-constant proposal-active u1)
(define-constant proposal-passed u2)
(define-constant proposal-rejected u3)
(define-constant proposal-executed u4)

;; IP asset registry
(define-map ip-assets
  { asset-id: uint }
  {
    owner: principal,
    asset-type: uint,
    title: (string-ascii 128),
    description: (string-ascii 512),
    patent-number: (optional (string-ascii 32)),
    filing-date: uint,
    expiration-date: (optional uint),
    valuation: uint,
    total-tokens: uint,
    available-tokens: uint,
    token-price: uint,
    is-active: bool,
    registration-block: uint
  }
)

;; Token ownership tracking
(define-map token-balances
  { asset-id: uint, holder: principal }
  { balance: uint }
)

;; Total token balances by holder
(define-map holder-balances
  { holder: principal }
  { total-balance: uint, assets-count: uint }
)

;; Governance proposals
(define-map proposals
  { proposal-id: uint }
  {
    asset-id: uint,
    proposer: principal,
    title: (string-ascii 128),
    description: (string-ascii 512),
    proposal-type: (string-ascii 32),
    voting-period-end: uint,
    votes-for: uint,
    votes-against: uint,
    total-voted: uint,
    status: uint,
    execution-data: (optional (string-ascii 256)),
    creation-block: uint
  }
)

;; Voting records
(define-map votes
  { proposal-id: uint, voter: principal }
  {
    vote-weight: uint,
    vote-choice: bool, ;; true = for, false = against
    vote-block: uint
  }
)

;; IP asset transactions
(define-map asset-transactions
  { tx-id: uint }
  {
    asset-id: uint,
    from: principal,
    to: principal,
    token-amount: uint,
    price-per-token: uint,
    total-price: uint,
    transaction-type: (string-ascii 16),
    transaction-block: uint
  }
)

;; Counters
(define-data-var asset-counter uint u0)
(define-data-var proposal-counter uint u0)
(define-data-var transaction-counter uint u0)

;; Global statistics
(define-data-var total-assets uint u0)
(define-data-var total-holders uint u0)
(define-data-var total-tokens-issued uint u0)
(define-data-var total-value-locked uint u0)

;; Fund parameters
(define-data-var minimum-proposal-tokens uint u1000)
(define-data-var voting-period-blocks uint u1440) ;; ~24 hours
(define-data-var governance-threshold uint u50) ;; 50% of tokens required

;; Public function to register IP asset
(define-public (register-ip-asset (asset-type uint) (title (string-ascii 128)) (description (string-ascii 512)) (patent-number (optional (string-ascii 32))) (filing-date uint) (expiration-date (optional uint)) (valuation uint) (total-tokens uint) (token-price uint))
  (let
    (
      (caller tx-sender)
      (asset-id (+ (var-get asset-counter) u1))
    )
    (asserts! (<= asset-type u3) (err u510))
    (asserts! (> (len title) u0) (err u511))
    (asserts! (> valuation u0) err-invalid-amount)
    (asserts! (> total-tokens u0) err-invalid-amount)
    (asserts! (> token-price u0) err-invalid-amount)
    
    (map-set ip-assets
      { asset-id: asset-id }
      {
        owner: caller,
        asset-type: asset-type,
        title: title,
        description: description,
        patent-number: patent-number,
        filing-date: filing-date,
        expiration-date: expiration-date,
        valuation: valuation,
        total-tokens: total-tokens,
        available-tokens: total-tokens,
        token-price: token-price,
        is-active: true,
        registration-block: block-height
      }
    )
    
    ;; Initialize owner balance
    (map-set token-balances
      { asset-id: asset-id, holder: caller }
      { balance: total-tokens }
    )
    
    ;; Update holder stats
    (let
      (
        (holder-stats (default-to { total-balance: u0, assets-count: u0 } (map-get? holder-balances { holder: caller })))
      )
      (map-set holder-balances
        { holder: caller }
        {
          total-balance: (+ (get total-balance holder-stats) total-tokens),
          assets-count: (+ (get assets-count holder-stats) u1)
        }
      )
    )
    
    (var-set asset-counter asset-id)
    (var-set total-assets (+ (var-get total-assets) u1))
    (var-set total-tokens-issued (+ (var-get total-tokens-issued) total-tokens))
    (var-set total-value-locked (+ (var-get total-value-locked) valuation))
    
    (ok asset-id)
  )
)

;; Public function to purchase tokens
(define-public (purchase-tokens (asset-id uint) (token-amount uint))
  (let
    (
      (caller tx-sender)
      (asset-info (unwrap! (map-get? ip-assets { asset-id: asset-id }) err-asset-not-found))
      (total-cost (* token-amount (get token-price asset-info)))
      (current-balance (default-to { balance: u0 } (map-get? token-balances { asset-id: asset-id, holder: caller })))
      (holder-stats (default-to { total-balance: u0, assets-count: u0 } (map-get? holder-balances { holder: caller })))
      (tx-id (+ (var-get transaction-counter) u1))
    )
    (asserts! (get is-active asset-info) (err u512))
    (asserts! (> token-amount u0) err-invalid-amount)
    (asserts! (<= token-amount (get available-tokens asset-info)) err-insufficient-tokens)
    
    ;; Update asset available tokens
    (map-set ip-assets
      { asset-id: asset-id }
      (merge asset-info {
        available-tokens: (- (get available-tokens asset-info) token-amount)
      })
    )
    
    ;; Update buyer balance
    (map-set token-balances
      { asset-id: asset-id, holder: caller }
      { balance: (+ (get balance current-balance) token-amount) }
    )
    
    ;; Update holder stats (new holder if first purchase)
    (let
      (
        (is-new-holder (is-eq (get total-balance holder-stats) u0))
      )
      (map-set holder-balances
        { holder: caller }
        {
          total-balance: (+ (get total-balance holder-stats) token-amount),
          assets-count: (if is-new-holder (+ (get assets-count holder-stats) u1) (get assets-count holder-stats))
        }
      )
      
      ;; Increment total holders if new
      (if is-new-holder
        (var-set total-holders (+ (var-get total-holders) u1))
        true
      )
    )
    
    ;; Record transaction
    (map-set asset-transactions
      { tx-id: tx-id }
      {
        asset-id: asset-id,
        from: (get owner asset-info),
        to: caller,
        token-amount: token-amount,
        price-per-token: (get token-price asset-info),
        total-price: total-cost,
        transaction-type: "purchase",
        transaction-block: block-height
      }
    )
    
    (var-set transaction-counter tx-id)
    (ok tx-id)
  )
)

;; Public function to transfer tokens
(define-public (transfer-tokens (asset-id uint) (recipient principal) (token-amount uint))
  (let
    (
      (caller tx-sender)
      (sender-balance (default-to { balance: u0 } (map-get? token-balances { asset-id: asset-id, holder: caller })))
      (recipient-balance (default-to { balance: u0 } (map-get? token-balances { asset-id: asset-id, holder: recipient })))
      (asset-info (unwrap! (map-get? ip-assets { asset-id: asset-id }) err-asset-not-found))
      (tx-id (+ (var-get transaction-counter) u1))
    )
    (asserts! (> token-amount u0) err-invalid-amount)
    (asserts! (>= (get balance sender-balance) token-amount) err-insufficient-tokens)
    (asserts! (not (is-eq caller recipient)) (err u513))
    
    ;; Update balances
    (map-set token-balances
      { asset-id: asset-id, holder: caller }
      { balance: (- (get balance sender-balance) token-amount) }
    )
    (map-set token-balances
      { asset-id: asset-id, holder: recipient }
      { balance: (+ (get balance recipient-balance) token-amount) }
    )
    
    ;; Record transaction
    (map-set asset-transactions
      { tx-id: tx-id }
      {
        asset-id: asset-id,
        from: caller,
        to: recipient,
        token-amount: token-amount,
        price-per-token: u0,
        total-price: u0,
        transaction-type: "transfer",
        transaction-block: block-height
      }
    )
    
    (var-set transaction-counter tx-id)
    (ok tx-id)
  )
)

;; Public function to create governance proposal
(define-public (create-proposal (asset-id uint) (title (string-ascii 128)) (description (string-ascii 512)) (proposal-type (string-ascii 32)) (execution-data (optional (string-ascii 256))))
  (let
    (
      (caller tx-sender)
      (proposal-id (+ (var-get proposal-counter) u1))
      (caller-balance (default-to { balance: u0 } (map-get? token-balances { asset-id: asset-id, holder: caller })))
      (asset-info (unwrap! (map-get? ip-assets { asset-id: asset-id }) err-asset-not-found))
    )
    (asserts! (get is-active asset-info) (err u514))
    (asserts! (>= (get balance caller-balance) (var-get minimum-proposal-tokens)) (err u515))
    (asserts! (> (len title) u0) (err u516))
    
    (map-set proposals
      { proposal-id: proposal-id }
      {
        asset-id: asset-id,
        proposer: caller,
        title: title,
        description: description,
        proposal-type: proposal-type,
        voting-period-end: (+ block-height (var-get voting-period-blocks)),
        votes-for: u0,
        votes-against: u0,
        total-voted: u0,
        status: proposal-active,
        execution-data: execution-data,
        creation-block: block-height
      }
    )
    
    (var-set proposal-counter proposal-id)
    (ok proposal-id)
  )
)

;; Public function to vote on proposal
(define-public (vote-on-proposal (proposal-id uint) (vote-for bool))
  (let
    (
      (caller tx-sender)
      (proposal-info (unwrap! (map-get? proposals { proposal-id: proposal-id }) err-invalid-proposal))
      (existing-vote (map-get? votes { proposal-id: proposal-id, voter: caller }))
      (voter-balance (default-to { balance: u0 } (map-get? token-balances { asset-id: (get asset-id proposal-info), holder: caller })))
      (vote-weight (get balance voter-balance))
    )
    (asserts! (is-eq (get status proposal-info) proposal-active) err-voting-not-active)
    (asserts! (<= block-height (get voting-period-end proposal-info)) err-voting-not-active)
    (asserts! (is-none existing-vote) err-already-voted)
    (asserts! (> vote-weight u0) err-insufficient-tokens)
    
    ;; Record vote
    (map-set votes
      { proposal-id: proposal-id, voter: caller }
      {
        vote-weight: vote-weight,
        vote-choice: vote-for,
        vote-block: block-height
      }
    )
    
    ;; Update proposal vote counts
    (map-set proposals
      { proposal-id: proposal-id }
      (merge proposal-info {
        votes-for: (if vote-for (+ (get votes-for proposal-info) vote-weight) (get votes-for proposal-info)),
        votes-against: (if vote-for (get votes-against proposal-info) (+ (get votes-against proposal-info) vote-weight)),
        total-voted: (+ (get total-voted proposal-info) vote-weight)
      })
    )
    
    (ok true)
  )
)

;; Public function to execute proposal (after voting period)
(define-public (execute-proposal (proposal-id uint))
  (let
    (
      (proposal-info (unwrap! (map-get? proposals { proposal-id: proposal-id }) err-invalid-proposal))
      (asset-info (unwrap! (map-get? ip-assets { asset-id: (get asset-id proposal-info) }) err-asset-not-found))
      (total-tokens (get total-tokens asset-info))
      (required-votes (/ (* total-tokens (var-get governance-threshold)) u100))
      (vote-passed (and (> (get votes-for proposal-info) (get votes-against proposal-info)) (>= (get votes-for proposal-info) required-votes)))
    )
    (asserts! (is-eq (get status proposal-info) proposal-active) (err u517))
    (asserts! (> block-height (get voting-period-end proposal-info)) (err u518))
    
    ;; Update proposal status
    (map-set proposals
      { proposal-id: proposal-id }
      (merge proposal-info {
        status: (if vote-passed proposal-passed proposal-rejected)
      })
    )
    
    (ok vote-passed)
  )
)

;; Read-only function to get asset info
(define-read-only (get-asset (asset-id uint))
  (map-get? ip-assets { asset-id: asset-id })
)

;; Read-only function to get token balance
(define-read-only (get-token-balance (asset-id uint) (holder principal))
  (default-to { balance: u0 } (map-get? token-balances { asset-id: asset-id, holder: holder }))
)

;; Read-only function to get holder stats
(define-read-only (get-holder-stats (holder principal))
  (default-to { total-balance: u0, assets-count: u0 } (map-get? holder-balances { holder: holder }))
)

;; Read-only function to get proposal info
(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals { proposal-id: proposal-id })
)

;; Read-only function to get vote
(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

;; Read-only function to get transaction
(define-read-only (get-transaction (tx-id uint))
  (map-get? asset-transactions { tx-id: tx-id })
)

;; Read-only function to get contract stats
(define-read-only (get-contract-stats)
  {
    total-assets: (var-get total-assets),
    total-holders: (var-get total-holders),
    total-tokens-issued: (var-get total-tokens-issued),
    total-value-locked: (var-get total-value-locked),
    asset-counter: (var-get asset-counter),
    proposal-counter: (var-get proposal-counter),
    transaction-counter: (var-get transaction-counter)
  }
)

;; Admin function to update governance parameters
(define-public (set-governance-params (min-proposal-tokens uint) (voting-period uint) (threshold uint))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) err-owner-only)
    (asserts! (<= threshold u100) (err u519))
    (var-set minimum-proposal-tokens min-proposal-tokens)
    (var-set voting-period-blocks voting-period)
    (var-set governance-threshold threshold)
    (ok true)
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
