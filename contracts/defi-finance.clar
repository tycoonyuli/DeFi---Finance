(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-insufficient-collateral (err u101))
(define-constant err-loan-not-found (err u102))
(define-constant err-loan-not-active (err u103))
(define-constant err-insufficient-payment (err u104))
(define-constant err-unauthorized (err u105))
(define-constant err-insufficient-balance (err u106))
(define-constant err-liquidation-not-allowed (err u107))
(define-constant err-collateral-insufficient (err u108))
(define-constant err-invalid-amount (err u109))

(define-constant loan-duration u144) 
(define-constant collateral-ratio u150) 
(define-constant interest-rate u10) 
(define-constant liquidation-threshold u120)

(define-data-var next-loan-id uint u1)

(define-map loans
  uint
  {
    borrower: principal,
    lender: principal,
    amount: uint,
    collateral-amount: uint,
    interest-rate: uint,
    start-block: uint,
    end-block: uint,
    status: (string-ascii 20),
    total-owed: uint
  }
)

(define-map user-collateral-balance principal uint)
(define-map user-stx-balance principal uint)

(define-public (deposit-collateral (amount uint))
  (let (
    (current-balance (default-to u0 (map-get? user-collateral-balance tx-sender)))
  )
    (asserts! (> amount u0) err-invalid-amount)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (map-set user-collateral-balance tx-sender (+ current-balance amount))
    (ok amount)
  )
)

(define-public (withdraw-collateral (amount uint))
  (let (
    (current-balance (default-to u0 (map-get? user-collateral-balance tx-sender)))
  )
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (>= current-balance amount) err-insufficient-balance)
    (map-set user-collateral-balance tx-sender (- current-balance amount))
    (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
    (ok amount)
  )
)

(define-public (create-loan-request (amount uint))
  (let (
    (loan-id (var-get next-loan-id))
    (required-collateral (/ (* amount collateral-ratio) u100))
    (current-collateral (default-to u0 (map-get? user-collateral-balance tx-sender)))
    (total-owed (+ amount (/ (* amount interest-rate) u100)))
  )
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (>= current-collateral required-collateral) err-insufficient-collateral)
    
    (map-set loans loan-id {
      borrower: tx-sender,
      lender: contract-owner,
      amount: amount,
      collateral-amount: required-collateral,
      interest-rate: interest-rate,
      start-block: stacks-block-height,
      end-block: (+ stacks-block-height loan-duration),
      status: "pending",
      total-owed: total-owed
    })
    
    (var-set next-loan-id (+ loan-id u1))
    (ok loan-id)
  )
)

(define-public (approve-loan (loan-id uint))
  (let (
    (loan-data (unwrap! (map-get? loans loan-id) err-loan-not-found))
    (borrower (get borrower loan-data))
    (amount (get amount loan-data))
    (collateral-amount (get collateral-amount loan-data))
    (current-collateral (default-to u0 (map-get? user-collateral-balance borrower)))
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (get status loan-data) "pending") err-loan-not-active)
    (asserts! (>= current-collateral collateral-amount) err-insufficient-collateral)
    
    (map-set user-collateral-balance borrower (- current-collateral collateral-amount))
    
    (map-set loans loan-id (merge loan-data { status: "active" }))
    
    (try! (stx-transfer? amount tx-sender borrower))
    
    (ok loan-id)
  )
)

(define-public (repay-loan (loan-id uint) (payment-amount uint))
  (let (
    (loan-data (unwrap! (map-get? loans loan-id) err-loan-not-found))
    (borrower (get borrower loan-data))
    (lender (get lender loan-data))
    (total-owed (get total-owed loan-data))
    (collateral-amount (get collateral-amount loan-data))
  )
    (asserts! (is-eq tx-sender borrower) err-unauthorized)
    (asserts! (is-eq (get status loan-data) "active") err-loan-not-active)
    (asserts! (>= payment-amount total-owed) err-insufficient-payment)
    
    (try! (stx-transfer? total-owed tx-sender lender))
    
    (map-set loans loan-id (merge loan-data { status: "repaid" }))
    
    (let (
      (current-collateral (default-to u0 (map-get? user-collateral-balance borrower)))
    )
      (map-set user-collateral-balance borrower (+ current-collateral collateral-amount))
    )
    
    (ok total-owed)
  )
)

(define-public (liquidate-loan (loan-id uint))
  (let (
    (loan-data (unwrap! (map-get? loans loan-id) err-loan-not-found))
    (borrower (get borrower loan-data))
    (lender (get lender loan-data))
    (amount (get amount loan-data))
    (collateral-amount (get collateral-amount loan-data))
    (end-block (get end-block loan-data))
    (current-collateral-value (get-collateral-value collateral-amount))
    (liquidation-value (/ (* amount liquidation-threshold) u100))
  )
    (asserts! (is-eq (get status loan-data) "active") err-loan-not-active)
    (asserts! 
      (or 
        (> stacks-block-height end-block)
        (< current-collateral-value liquidation-value)
      ) 
      err-liquidation-not-allowed
    )
    
    (map-set loans loan-id (merge loan-data { status: "liquidated" }))
    
    (try! (as-contract (stx-transfer? collateral-amount tx-sender lender)))
    
    (ok collateral-amount)
  )
)

(define-public (extend-loan (loan-id uint) (additional-blocks uint))
  (let (
    (loan-data (unwrap! (map-get? loans loan-id) err-loan-not-found))
    (borrower (get borrower loan-data))
    (extension-fee (/ (* (get amount loan-data) u5) u100))
  )
    (asserts! (is-eq tx-sender borrower) err-unauthorized)
    (asserts! (is-eq (get status loan-data) "active") err-loan-not-active)
    (asserts! (> additional-blocks u0) err-invalid-amount)
    
    (try! (stx-transfer? extension-fee tx-sender contract-owner))
    
    (map-set loans loan-id 
      (merge loan-data { 
        end-block: (+ (get end-block loan-data) additional-blocks),
        total-owed: (+ (get total-owed loan-data) extension-fee)
      })
    )
    
    (ok (get end-block (unwrap! (map-get? loans loan-id) err-loan-not-found)))
  )
)

(define-public (calculate-interest (loan-id uint))
  (let (
    (loan-data (unwrap! (map-get? loans loan-id) err-loan-not-found))
    (amount (get amount loan-data))
    (blocks-elapsed (- stacks-block-height (get start-block loan-data)))
    (interest (/ (* amount interest-rate blocks-elapsed) (* u100 u144)))
  )
    (ok interest)
  )
)

(define-read-only (get-loan (loan-id uint))
  (map-get? loans loan-id)
)

(define-read-only (get-user-collateral (user principal))
  (default-to u0 (map-get? user-collateral-balance user))
)

(define-read-only (get-collateral-value (collateral-amount uint))
  collateral-amount
)

(define-read-only (get-loan-health (loan-id uint))
  (match (map-get? loans loan-id)
    loan-data
    (let (
      (collateral-value (get-collateral-value (get collateral-amount loan-data)))
      (debt-value (get total-owed loan-data))
      (health-ratio (if (> debt-value u0) (/ (* collateral-value u100) debt-value) u0))
    )
      (ok health-ratio)
    )
    err-loan-not-found
  )
)

(define-read-only (get-active-loans-count)
  (var-get next-loan-id)
)

(define-read-only (is-loan-overdue (loan-id uint))
  (match (map-get? loans loan-id)
    loan-data
    (ok (> stacks-block-height (get end-block loan-data)))
    err-loan-not-found
  )
)

(define-read-only (get-contract-balance)
  (stx-get-balance (as-contract tx-sender))
)

(define-public (emergency-withdraw)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (try! (as-contract (stx-transfer? (stx-get-balance tx-sender) tx-sender contract-owner)))
    (ok true)
  )
)

(define-public (update-loan-status (loan-id uint) (new-status (string-ascii 20)))
  (let (
    (loan-data (unwrap! (map-get? loans loan-id) err-loan-not-found))
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set loans loan-id (merge loan-data { status: new-status }))
    (ok true)
  )
)

(define-public (partial-repayment (loan-id uint) (payment-amount uint))
  (let (
    (loan-data (unwrap! (map-get? loans loan-id) err-loan-not-found))
    (borrower (get borrower loan-data))
    (lender (get lender loan-data))
    (current-owed (get total-owed loan-data))
  )
    (asserts! (is-eq tx-sender borrower) err-unauthorized)
    (asserts! (is-eq (get status loan-data) "active") err-loan-not-active)
    (asserts! (> payment-amount u0) err-invalid-amount)
    (asserts! (<= payment-amount current-owed) err-invalid-amount)
    
    (try! (stx-transfer? payment-amount tx-sender lender))
    
    (let (
      (new-owed (- current-owed payment-amount))
    )
      (if (is-eq new-owed u0)
        (let (
          (collateral-amount (get collateral-amount loan-data))
          (current-collateral (default-to u0 (map-get? user-collateral-balance borrower)))
        )
          (map-set loans loan-id (merge loan-data { status: "repaid", total-owed: u0 }))
          (map-set user-collateral-balance borrower (+ current-collateral collateral-amount))
          (ok u0)
        )
        (begin
          (map-set loans loan-id (merge loan-data { total-owed: new-owed }))
          (ok new-owed)
        )
      )
    )
  )
)

(define-public (get-loan-payment-info (loan-id uint))
  (let (
    (loan-data (unwrap! (map-get? loans loan-id) err-loan-not-found))
  )
    (ok {
      total-owed: (get total-owed loan-data),
      due-block: (get end-block loan-data),
      blocks-remaining: (if (> (get end-block loan-data) stacks-block-height) 
                          (- (get end-block loan-data) stacks-block-height) 
                          u0),
      is-overdue: (> stacks-block-height (get end-block loan-data))
    })
  )
)

(define-public (batch-liquidate-overdue-loans (loan-ids (list 10 uint)))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map liquidate-if-overdue loan-ids))
  )
)

(define-private (liquidate-if-overdue (loan-id uint))
  (match (map-get? loans loan-id)
    loan-data
    (if (and 
          (is-eq (get status loan-data) "active")
          (> stacks-block-height (get end-block loan-data)))
      (liquidate-loan loan-id)
      (ok u0)
    )
    (ok u0)
  )
)

(define-read-only (get-platform-stats)
  (let (
    (total-loans (- (var-get next-loan-id) u1))
    (contract-balance (stx-get-balance (as-contract tx-sender)))
  )
    (ok {
      total-loans: total-loans,
      contract-balance: contract-balance,
      interest-rate: interest-rate,
      collateral-ratio: collateral-ratio,
      loan-duration: loan-duration
    })
  )
)

(define-read-only (get-user-dashboard (user principal))
  (let (
    (collateral-balance (get-user-collateral user))
    (max-loan-amount (/ (* collateral-balance u100) collateral-ratio))
  )
    (ok {
      collateral-balance: collateral-balance,
      max-loan-amount: max-loan-amount,
      available-to-withdraw: collateral-balance
    })
  )
)

(define-public (force-liquidate (loan-id uint))
  (let (
    (loan-data (unwrap! (map-get? loans loan-id) err-loan-not-found))
    (current-health (unwrap! (get-loan-health loan-id) err-loan-not-found))
  )
    (asserts! (is-eq (get status loan-data) "active") err-loan-not-active)
    (asserts! (< current-health liquidation-threshold) err-liquidation-not-allowed)
    
    (liquidate-loan loan-id)
  )
)
