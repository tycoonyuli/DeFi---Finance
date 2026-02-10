(define-trait flash-loan-receiver
  (
    (execute-operation (uint) (response bool uint))
  )
)

(define-constant contract-owner tx-sender)

(define-public (transfer-loan (loan-id uint) (new-borrower principal))
  (let (
    (loan-data (unwrap! (map-get? loans loan-id) err-loan-not-found))
    (borrower (get borrower loan-data))
    (status (get status loan-data))
    (collateral-amount (get collateral-amount loan-data))
    (old-borrower-balance (default-to u0 (map-get? user-collateral-balance borrower)))
    (new-borrower-balance (default-to u0 (map-get? user-collateral-balance new-borrower)))
    (delegate (map-get? loan-delegations loan-id))
  )
    (asserts! (is-eq tx-sender borrower) err-unauthorized)
    (asserts! (is-eq status "active") err-loan-not-active)
    (asserts! (not (is-eq new-borrower borrower)) err-invalid-amount)
    (asserts! (>= new-borrower-balance collateral-amount) err-insufficient-collateral)
    (map-set user-collateral-balance borrower (+ old-borrower-balance collateral-amount))
    (map-set user-collateral-balance new-borrower (- new-borrower-balance collateral-amount))
    (map-set loans loan-id (merge loan-data { borrower: new-borrower }))
    (match delegate d (map-delete loan-delegations loan-id) true)
    (ok new-borrower)
  )
)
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
(define-constant auction-duration u72)
(define-constant min-bid-increment u1000)
(define-constant flash-loan-fee-basis-points u10)

(define-data-var next-loan-id uint u1)
(define-data-var next-auction-id uint u1)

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

(define-map auctions
  uint
  {
    loan-id: uint,
    collateral-amount: uint,
    min-bid: uint,
    highest-bid: uint,
    highest-bidder: (optional principal),
    start-block: uint,
    end-block: uint,
    status: (string-ascii 20),
    borrower: principal,
    lender: principal,
    debt-amount: uint
  }
)

(define-map auction-bids
  { auction-id: uint, bidder: principal }
  { bid-amount: uint, stacks-block-height: uint }
)

(define-map user-collateral-balance principal uint)
(define-map user-stx-balance principal uint)
(define-map pending-bid-refunds principal uint)
(define-map loan-delegations uint principal)
(define-map delegation-history { loan-id: uint, delegated-to: principal } { delegated-at-block: uint, revoked-at-block: (optional uint) })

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

(define-public (repay-with-collateral (loan-id uint))
  (let (
    (loan-data (unwrap! (map-get? loans loan-id) err-loan-not-found))
    (borrower (get borrower loan-data))
    (lender (get lender loan-data))
    (total-owed (get total-owed loan-data))
    (collateral-amount (get collateral-amount loan-data))
    (borrower-balance (default-to u0 (map-get? user-collateral-balance borrower)))
  )
    (asserts! (is-eq tx-sender borrower) err-unauthorized)
    (asserts! (is-eq (get status loan-data) "active") err-loan-not-active)
    (asserts! (>= collateral-amount total-owed) err-insufficient-collateral)
    
    (try! (as-contract (stx-transfer? total-owed tx-sender lender)))
    
    (map-set loans loan-id (merge loan-data { status: "repaid" }))
    (map-set user-collateral-balance borrower (+ borrower-balance (- collateral-amount total-owed)))
    
    (ok total-owed)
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
    (auction-id (var-get next-auction-id))
    (min-bid (/ (* (get total-owed loan-data) u80) u100))
  )
    (asserts! (is-eq (get status loan-data) "active") err-loan-not-active)
    (asserts! 
      (or 
        (> stacks-block-height end-block)
        (< current-collateral-value liquidation-value)
      ) 
      err-liquidation-not-allowed
    )
    
    (map-set loans loan-id (merge loan-data { status: "in-auction" }))
    
    (map-set auctions auction-id {
      loan-id: loan-id,
      collateral-amount: collateral-amount,
      min-bid: min-bid,
      highest-bid: u0,
      highest-bidder: none,
      start-block: stacks-block-height,
      end-block: (+ stacks-block-height auction-duration),
      status: "active",
      borrower: borrower,
      lender: lender,
      debt-amount: (get total-owed loan-data)
    })
    
    (var-set next-auction-id (+ auction-id u1))
    
    (ok auction-id)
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

(define-public (place-bid (auction-id uint) (bid-amount uint))
  (let (
    (auction-data (unwrap! (map-get? auctions auction-id) err-loan-not-found))
    (current-highest-bid (get highest-bid auction-data))
    (current-highest-bidder (get highest-bidder auction-data))
    (min-required-bid (+ current-highest-bid min-bid-increment))
  )
    (asserts! (is-eq (get status auction-data) "active") err-loan-not-active)
    (asserts! (< stacks-block-height (get end-block auction-data)) err-liquidation-not-allowed)
    (asserts! (>= bid-amount (get min-bid auction-data)) err-insufficient-payment)
    (asserts! (>= bid-amount min-required-bid) err-insufficient-payment)
    
    (try! (stx-transfer? bid-amount tx-sender (as-contract tx-sender)))
    
    (match current-highest-bidder
      previous-bidder
      (let (
        (refund-amount (default-to u0 (map-get? pending-bid-refunds previous-bidder)))
      )
        (map-set pending-bid-refunds previous-bidder (+ refund-amount current-highest-bid))
      )
      true
    )
    
    (map-set auctions auction-id (merge auction-data {
      highest-bid: bid-amount,
      highest-bidder: (some tx-sender)
    }))
    
    (map-set auction-bids { auction-id: auction-id, bidder: tx-sender } {
      bid-amount: bid-amount,
      stacks-block-height: stacks-block-height
    })
    
    (ok bid-amount)
  )
)

(define-public (finalize-auction (auction-id uint))
  (let (
    (auction-data (unwrap! (map-get? auctions auction-id) err-loan-not-found))
    (highest-bid (get highest-bid auction-data))
    (highest-bidder (get highest-bidder auction-data))
    (borrower (get borrower auction-data))
    (lender (get lender auction-data))
    (debt-amount (get debt-amount auction-data))
    (collateral-amount (get collateral-amount auction-data))
    (loan-id (get loan-id auction-data))
  )
    (asserts! (is-eq (get status auction-data) "active") err-loan-not-active)
    (asserts! (>= stacks-block-height (get end-block auction-data)) err-liquidation-not-allowed)
    
    (map-set auctions auction-id (merge auction-data { status: "completed" }))
    
    (match highest-bidder
      winner
      (let (
        (proceeds-to-lender (if (>= highest-bid debt-amount) debt-amount highest-bid))
        (surplus-to-borrower (if (> highest-bid debt-amount) (- highest-bid debt-amount) u0))
      )
        (try! (as-contract (stx-transfer? collateral-amount tx-sender winner)))
        (try! (as-contract (stx-transfer? proceeds-to-lender tx-sender lender)))
        
        (if (> surplus-to-borrower u0)
          (try! (as-contract (stx-transfer? surplus-to-borrower tx-sender borrower)))
          true
        )
        
        (map-set loans loan-id (unwrap! (map-get? loans loan-id) err-loan-not-found))
        (ok highest-bid)
      )
      (begin
        (try! (as-contract (stx-transfer? collateral-amount tx-sender lender)))
        (map-set loans loan-id (unwrap! (map-get? loans loan-id) err-loan-not-found))
        (ok u0)
      )
    )
  )
)

(define-public (claim-bid-refund)
  (let (
    (refund-amount (default-to u0 (map-get? pending-bid-refunds tx-sender)))
  )
    (asserts! (> refund-amount u0) err-insufficient-balance)
    
    (map-delete pending-bid-refunds tx-sender)
    (try! (as-contract (stx-transfer? refund-amount tx-sender tx-sender)))
    
    (ok refund-amount)
  )
)

(define-read-only (get-auction (auction-id uint))
  (map-get? auctions auction-id)
)

(define-read-only (get-auction-bid (auction-id uint) (bidder principal))
  (map-get? auction-bids { auction-id: auction-id, bidder: bidder })
)

(define-read-only (get-pending-refund (user principal))
  (default-to u0 (map-get? pending-bid-refunds user))
)

(define-read-only (get-active-auctions-count)
  (var-get next-auction-id)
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

(define-public (delegate-loan (loan-id uint) (delegate-to principal))
  (let (
    (loan-data (unwrap! (map-get? loans loan-id) err-loan-not-found))
    (borrower (get borrower loan-data))
    (current-delegation (map-get? loan-delegations loan-id))
  )
    (asserts! (is-eq tx-sender borrower) err-unauthorized)
    (asserts! (is-eq (get status loan-data) "active") err-loan-not-active)
    (asserts! (not (is-eq delegate-to borrower)) err-invalid-amount)

    (match current-delegation
      existing-delegate
      (map-set delegation-history { loan-id: loan-id, delegated-to: existing-delegate } {
        delegated-at-block: u0,
        revoked-at-block: (some stacks-block-height)
      })
      true
    )

    (map-set loan-delegations loan-id delegate-to)
    (map-set delegation-history { loan-id: loan-id, delegated-to: delegate-to } {
      delegated-at-block: stacks-block-height,
      revoked-at-block: none
    })

    (ok delegate-to)
  )
)

(define-public (revoke-delegation (loan-id uint))
  (let (
    (loan-data (unwrap! (map-get? loans loan-id) err-loan-not-found))
    (borrower (get borrower loan-data))
    (current-delegate (map-get? loan-delegations loan-id))
  )
    (asserts! (is-eq tx-sender borrower) err-unauthorized)
    (asserts! (is-some current-delegate) err-invalid-amount)

    (let (
      (delegate-address (unwrap! current-delegate err-invalid-amount))
    )
      (map-set delegation-history { loan-id: loan-id, delegated-to: delegate-address } {
        delegated-at-block: u0,
        revoked-at-block: (some stacks-block-height)
      })
      (map-delete loan-delegations loan-id)
      (ok true)
    )
  )
)

(define-public (repay-loan-delegated (loan-id uint) (payment-amount uint))
  (let (
    (loan-data (unwrap! (map-get? loans loan-id) err-loan-not-found))
    (borrower (get borrower loan-data))
    (lender (get lender loan-data))
    (total-owed (get total-owed loan-data))
    (collateral-amount (get collateral-amount loan-data))
    (delegate (map-get? loan-delegations loan-id))
  )
    (asserts! (is-some delegate) err-unauthorized)
    (asserts! (is-eq tx-sender (unwrap! delegate err-unauthorized)) err-unauthorized)
    (asserts! (is-eq (get status loan-data) "active") err-loan-not-active)
    (asserts! (>= payment-amount total-owed) err-insufficient-payment)

    (try! (stx-transfer? total-owed tx-sender lender))

    (map-set loans loan-id (merge loan-data { status: "repaid" }))

    (let (
      (current-collateral (default-to u0 (map-get? user-collateral-balance borrower)))
    )
      (map-set user-collateral-balance borrower (+ current-collateral collateral-amount))
    )

    (map-delete loan-delegations loan-id)

    (ok total-owed)
  )
)

(define-read-only (get-loan-delegate (loan-id uint))
  (map-get? loan-delegations loan-id)
)

(define-read-only (is-loan-delegated (loan-id uint))
  (is-some (map-get? loan-delegations loan-id))
)

(define-public (flash-loan (amount uint) (borrower <flash-loan-receiver>))
  (let (
    (pre-bal (stx-get-balance (as-contract tx-sender)))
    (fee (/ (* amount flash-loan-fee-basis-points) u10000))
  )
    ;; Ensure contract has enough funds
    (asserts! (<= amount pre-bal) err-insufficient-balance)
    
    ;; Transfer loan amount to borrower
    (try! (as-contract (stx-transfer? amount tx-sender (contract-of borrower))))
    
    ;; Execute the operation on the borrower's contract
    (try! (contract-call? borrower execute-operation amount))
    
    ;; Verify the funds have been returned plus the fee
    (asserts! (>= (stx-get-balance (as-contract tx-sender)) (+ pre-bal fee)) err-insufficient-payment)
    
    (ok amount)
  )
)
