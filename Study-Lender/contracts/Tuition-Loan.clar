;; Student Loan Smart Contract
;; A comprehensive lending platform for educational loans

;; Contract Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-loan-exists (err u103))
(define-constant err-insufficient-funds (err u104))
(define-constant err-payment-too-small (err u105))
(define-constant err-loan-not-active (err u106))
(define-constant err-loan-defaulted (err u107))
(define-constant err-invalid-amount (err u108))
(define-constant err-invalid-term (err u109))
(define-constant err-invalid-rate (err u110))
(define-constant err-loan-already-paid (err u111))
(define-constant err-early-payment (err u112))
(define-constant err-invalid-principal (err u113))
(define-constant err-list-overflow (err u114))
(define-constant err-contract-paused (err u115))

;; Contract Variables
(define-data-var next-loan-id uint u1)
(define-data-var total-loans-issued uint u0)
(define-data-var total-amount-disbursed uint u0)
(define-data-var total-amount-repaid uint u0)
(define-data-var contract-paused bool false)
(define-data-var min-loan-amount uint u1000000) ;; 1 STX minimum
(define-data-var max-loan-amount uint u100000000000) ;; 100,000 STX maximum
(define-data-var default-interest-rate uint u500) ;; 5% (500 basis points)

;; Loan Status Enumeration
(define-constant LOAN-STATUS-PENDING u0)
(define-constant LOAN-STATUS-ACTIVE u1)
(define-constant LOAN-STATUS-REPAID u2)
(define-constant LOAN-STATUS-DEFAULTED u3)
(define-constant LOAN-STATUS-CANCELLED u4)

;; Data Maps
(define-map loans
  { loan-id: uint }
  {
    borrower: principal,
    amount: uint,
    interest-rate: uint, ;; basis points (e.g., 500 = 5%)
    term-months: uint,
    monthly-payment: uint,
    total-amount: uint, ;; amount + interest
    amount-paid: uint,
    payments-made: uint,
    status: uint,
    created-at: uint,
    due-date: uint,
    last-payment: uint,
    school: (string-ascii 100),
    program: (string-ascii 100)
  }
)

(define-map borrower-loans
  { borrower: principal }
  { loan-ids: (list 50 uint) }
)

(define-map payment-history
  { loan-id: uint, payment-id: uint }
  {
    amount: uint,
    timestamp: uint,
    remaining-balance: uint
  }
)

(define-map loan-payment-count
  { loan-id: uint }
  { count: uint }
)

(define-map authorized-lenders
  { lender: principal }
  { authorized: bool, max-loan-amount: uint }
)

;; Input validation functions
(define-private (is-valid-principal (addr principal))
  (not (is-eq addr 'ST000000000000000000002AMW42H)))

(define-private (is-valid-string (str (string-ascii 100)))
  (and (> (len str) u0) (<= (len str) u100)))

(define-private (is-valid-loan-amount (amount uint))
  (and (>= amount (var-get min-loan-amount)) 
       (<= amount (var-get max-loan-amount))
       (> amount u0)))

(define-private (is-valid-max-amount (amount uint))
  (and (> amount u0) (<= amount u1000000000000))) ;; Reasonable upper limit

(define-private (is-valid-loan-id (loan-id uint))
  (and (> loan-id u0) (< loan-id (var-get next-loan-id))))

(define-private (is-valid-withdrawal-amount (amount uint))
  (and (> amount u0) (<= amount (stx-get-balance (as-contract tx-sender)))))

;; Authorization Functions
(define-public (authorize-lender (lender principal) (max-amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-valid-principal lender) err-invalid-principal)
    (asserts! (is-valid-max-amount max-amount) err-invalid-amount)
    (ok (map-set authorized-lenders { lender: lender } 
                 { authorized: true, max-loan-amount: max-amount }))))

(define-public (revoke-lender (lender principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-valid-principal lender) err-invalid-principal)
    (ok (map-delete authorized-lenders { lender: lender }))))

(define-read-only (is-authorized-lender (lender principal))
  (default-to false (get authorized (map-get? authorized-lenders { lender: lender }))))

;; Loan Application Function
(define-public (apply-for-loan 
  (amount uint) 
  (term-months uint) 
  (school (string-ascii 100)) 
  (program (string-ascii 100))
  (interest-rate-override (optional uint)))
  
  (let (
    (loan-id (var-get next-loan-id))
    (interest-rate (default-to (var-get default-interest-rate) interest-rate-override))
    (monthly-interest-rate (/ interest-rate u1200)) ;; Convert annual % to monthly decimal
    (total-interest (/ (* amount interest-rate term-months) u1200))
    (total-amount (+ amount total-interest))
    (monthly-payment (/ total-amount term-months))
    (current-time stacks-block-height)
    (due-date (+ current-time (* term-months u144))) ;; ~144 blocks per month (assuming 10 min blocks)
  )
    
    ;; Validations
    (asserts! (not (var-get contract-paused)) err-contract-paused)
    (asserts! (is-valid-loan-amount amount) err-invalid-amount)
    (asserts! (and (>= term-months u6) (<= term-months u120)) err-invalid-term)
    (asserts! (and (>= interest-rate u100) (<= interest-rate u2000)) err-invalid-rate)
    (asserts! (is-valid-string school) err-invalid-amount)
    (asserts! (is-valid-string program) err-invalid-amount)
    
    ;; Create loan record
    (map-set loans
      { loan-id: loan-id }
      {
        borrower: tx-sender,
        amount: amount,
        interest-rate: interest-rate,
        term-months: term-months,
        monthly-payment: monthly-payment,
        total-amount: total-amount,
        amount-paid: u0,
        payments-made: u0,
        status: LOAN-STATUS-PENDING,
        created-at: current-time,
        due-date: due-date,
        last-payment: u0,
        school: school,
        program: program
      }
    )
    
    ;; Update borrower's loan list
    (let ((current-loans (default-to (list) (get loan-ids (map-get? borrower-loans { borrower: tx-sender })))))
      (map-set borrower-loans 
        { borrower: tx-sender } 
        { loan-ids: (unwrap! (as-max-len? (append current-loans loan-id) u50) err-list-overflow) }))
    
    ;; Initialize payment count
    (map-set loan-payment-count { loan-id: loan-id } { count: u0 })
    
    ;; Update contract state
    (var-set next-loan-id (+ loan-id u1))
    (var-set total-loans-issued (+ (var-get total-loans-issued) u1))
    
    (ok loan-id)
  )
)

;; Loan Approval Function (for authorized lenders)
(define-public (approve-loan (loan-id uint))
  (let ((loan (unwrap! (map-get? loans { loan-id: loan-id }) err-not-found)))
    
    ;; Validations
    (asserts! (is-authorized-lender tx-sender) err-unauthorized)
    (asserts! (is-valid-loan-id loan-id) err-not-found)
    (asserts! (is-eq (get status loan) LOAN-STATUS-PENDING) err-loan-not-active)
    
    ;; Check lender's authorization limit
    (let ((lender-info (unwrap! (map-get? authorized-lenders { lender: tx-sender }) err-unauthorized)))
      (asserts! (<= (get amount loan) (get max-loan-amount lender-info)) err-insufficient-funds))
    
    ;; Transfer funds to borrower
    (try! (stx-transfer? (get amount loan) tx-sender (get borrower loan)))
    
    ;; Update loan status
    (map-set loans
      { loan-id: loan-id }
      (merge loan { status: LOAN-STATUS-ACTIVE })
    )
    
    ;; Update contract statistics
    (var-set total-amount-disbursed (+ (var-get total-amount-disbursed) (get amount loan)))
    
    (ok true)
  )
)

;; Payment Function
(define-public (make-payment (loan-id uint) (payment-amount uint))
  (let (
    (loan (unwrap! (map-get? loans { loan-id: loan-id }) err-not-found))
    (current-time stacks-block-height)
    (payment-count (default-to u0 (get count (map-get? loan-payment-count { loan-id: loan-id }))))
  )
    
    ;; Validations
    (asserts! (is-valid-loan-id loan-id) err-not-found)
    (asserts! (> payment-amount u0) err-invalid-amount)
    (asserts! (is-eq (get borrower loan) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status loan) LOAN-STATUS-ACTIVE) err-loan-not-active)
    (asserts! (>= payment-amount (get monthly-payment loan)) err-payment-too-small)
    (asserts! (< (get amount-paid loan) (get total-amount loan)) err-loan-already-paid)
    
    (let (
      (new-amount-paid (+ (get amount-paid loan) payment-amount))
      (remaining-balance (- (get total-amount loan) new-amount-paid))
      (new-payments-made (+ (get payments-made loan) u1))
      (new-status (if (>= new-amount-paid (get total-amount loan)) LOAN-STATUS-REPAID LOAN-STATUS-ACTIVE))
    )
      
      ;; Process payment
      (try! (stx-transfer? payment-amount tx-sender contract-owner))
      
      ;; Record payment in history
      (map-set payment-history
        { loan-id: loan-id, payment-id: payment-count }
        {
          amount: payment-amount,
          timestamp: current-time,
          remaining-balance: remaining-balance
        }
      )
      
      ;; Update payment count
      (map-set loan-payment-count 
        { loan-id: loan-id } 
        { count: (+ payment-count u1) })
      
      ;; Update loan record
      (map-set loans
        { loan-id: loan-id }
        (merge loan {
          amount-paid: new-amount-paid,
          payments-made: new-payments-made,
          status: new-status,
          last-payment: current-time
        })
      )
      
      ;; Update contract statistics
      (var-set total-amount-repaid (+ (var-get total-amount-repaid) payment-amount))
      
      (ok remaining-balance)
    )
  )
)

;; Default Loan Function (for contract owner)
(define-public (default-loan (loan-id uint))
  (let ((loan (unwrap! (map-get? loans { loan-id: loan-id }) err-not-found)))
    
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-valid-loan-id loan-id) err-not-found)
    (asserts! (is-eq (get status loan) LOAN-STATUS-ACTIVE) err-loan-not-active)
    
    ;; Update loan status to defaulted
    (map-set loans
      { loan-id: loan-id }
      (merge loan { status: LOAN-STATUS-DEFAULTED })
    )
    
    (ok true)
  )
)

;; Read Functions
(define-read-only (get-loan (loan-id uint))
  (map-get? loans { loan-id: loan-id }))

(define-read-only (get-borrower-loans (borrower principal))
  (map-get? borrower-loans { borrower: borrower }))

(define-read-only (get-payment-history (loan-id uint) (payment-id uint))
  (map-get? payment-history { loan-id: loan-id, payment-id: payment-id }))

(define-read-only (get-loan-payment-count (loan-id uint))
  (default-to u0 (get count (map-get? loan-payment-count { loan-id: loan-id }))))

(define-read-only (get-contract-stats)
  {
    total-loans: (var-get total-loans-issued),
    total-disbursed: (var-get total-amount-disbursed),
    total-repaid: (var-get total-amount-repaid),
    next-loan-id: (var-get next-loan-id),
    contract-paused: (var-get contract-paused)
  })

(define-read-only (calculate-loan-details (amount uint) (term-months uint) (interest-rate uint))
  (let (
    (total-interest (/ (* amount interest-rate term-months) u1200))
    (total-amount (+ amount total-interest))
    (monthly-payment (/ total-amount term-months))
  )
    {
      principal: amount,
      interest-rate: interest-rate,
      term-months: term-months,
      total-interest: total-interest,
      total-amount: total-amount,
      monthly-payment: monthly-payment
    }
  ))

(define-read-only (get-remaining-balance (loan-id uint))
  (match (map-get? loans { loan-id: loan-id })
    loan (ok (- (get total-amount loan) (get amount-paid loan)))
    err-not-found))

(define-read-only (is-loan-overdue (loan-id uint))
  (match (map-get? loans { loan-id: loan-id })
    loan 
      (let ((current-time stacks-block-height))
        (ok (> current-time (get due-date loan))))
    err-not-found))

;; Admin Functions
(define-public (pause-contract)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-paused true)
    (ok true)))

(define-public (unpause-contract)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-paused false)
    (ok true)))

(define-public (update-loan-limits (min-amount uint) (max-amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (< min-amount max-amount) err-invalid-amount)
    (asserts! (> min-amount u0) err-invalid-amount)
    (asserts! (<= max-amount u1000000000000) err-invalid-amount) ;; Reasonable upper limit
    (var-set min-loan-amount min-amount)
    (var-set max-loan-amount max-amount)
    (ok true)))

(define-public (update-default-interest-rate (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (and (>= new-rate u100) (<= new-rate u2000)) err-invalid-rate)
    (var-set default-interest-rate new-rate)
    (ok true)))

;; Emergency withdrawal function for contract owner
(define-public (emergency-withdraw (amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-valid-withdrawal-amount amount) err-invalid-amount)
    (try! (stx-transfer? amount (as-contract tx-sender) tx-sender))
    (ok true)))

;; Get contract balance
(define-read-only (get-contract-balance)
  (stx-get-balance (as-contract tx-sender)))

;; Utility function to check if a loan exists
(define-read-only (loan-exists (loan-id uint))
  (is-some (map-get? loans { loan-id: loan-id })))

;; Function to get multiple loan details at once
(define-read-only (get-multiple-loans (loan-ids (list 10 uint)))
  (map get-loan loan-ids))