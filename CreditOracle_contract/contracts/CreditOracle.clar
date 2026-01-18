;; title: CreditOracle
;; version: 1.0.0
;; summary: Lending protocol reputation oracle for tracking borrower creditworthiness
;; description: On-chain credit scoring system that tracks repayment history, collateral management,
;;              and calculates creditworthiness scores for DeFi lending protocols

;; traits
;;

;; token definitions
;;

;; constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-BORROWER-NOT-FOUND (err u101))
(define-constant ERR-INVALID-SCORE (err u102))
(define-constant ERR-LOAN-NOT-FOUND (err u103))
(define-constant ERR-LOAN-ALREADY-EXISTS (err u104))
(define-constant ERR-INVALID-AMOUNT (err u105))
(define-constant ERR-LOAN-NOT-ACTIVE (err u106))
(define-constant ERR-ORACLE-NOT-AUTHORIZED (err u107))
(define-constant ERR-BORROWER-ALREADY-EXISTS (err u108))

;; Score boundaries
(define-constant MIN-CREDIT-SCORE u300)
(define-constant MAX-CREDIT-SCORE u850)
(define-constant DEFAULT-CREDIT-SCORE u500)

;; Loan status constants
(define-constant LOAN-STATUS-ACTIVE u1)
(define-constant LOAN-STATUS-REPAID u2)
(define-constant LOAN-STATUS-DEFAULTED u3)
(define-constant LOAN-STATUS-LIQUIDATED u4)

;; Score adjustment weights
(define-constant REPAYMENT-BONUS u10)
(define-constant ON-TIME-BONUS u5)
(define-constant DEFAULT-PENALTY u50)
(define-constant LATE-PAYMENT-PENALTY u15)
(define-constant LIQUIDATION-PENALTY u30)

;; data vars
(define-data-var total-borrowers uint u0)
(define-data-var total-loans uint u0)
(define-data-var next-loan-id uint u1)

;; data maps

;; Borrower credit profile
(define-map borrower-profiles
    principal
    {
        credit-score: uint,
        total-loans: uint,
        successful-repayments: uint,
        defaults: uint,
        late-payments: uint,
        total-borrowed: uint,
        total-repaid: uint,
        total-collateral-deposited: uint,
        registration-block: uint,
        last-activity-block: uint,
        is-active: bool
    }
)

;; Loan records
(define-map loans
    uint
    {
        borrower: principal,
        principal-amount: uint,
        collateral-amount: uint,
        collateral-ratio: uint,
        interest-rate: uint,
        start-block: uint,
        due-block: uint,
        status: uint,
        amount-repaid: uint,
        lending-protocol: principal
    }
)

;; Borrower to loan IDs mapping (tracks active loans)
(define-map borrower-loans
    principal
    (list 20 uint)
)

;; Authorized oracles that can update scores
(define-map authorized-oracles
    principal
    bool
)

;; Lending protocol whitelist
(define-map authorized-protocols
    principal
    bool
)

;; public functions

;; Register a new borrower in the system
(define-public (register-borrower (borrower principal))
    (let
        (
            (existing-profile (map-get? borrower-profiles borrower))
        )
        (asserts! (or (is-eq tx-sender CONTRACT-OWNER) (is-authorized-oracle tx-sender)) ERR-NOT-AUTHORIZED)
        (asserts! (is-none existing-profile) ERR-BORROWER-ALREADY-EXISTS)

        (map-set borrower-profiles borrower
            {
                credit-score: DEFAULT-CREDIT-SCORE,
                total-loans: u0,
                successful-repayments: u0,
                defaults: u0,
                late-payments: u0,
                total-borrowed: u0,
                total-repaid: u0,
                total-collateral-deposited: u0,
                registration-block: stacks-block-height,
                last-activity-block: stacks-block-height,
                is-active: true
            }
        )
        (var-set total-borrowers (+ (var-get total-borrowers) u1))
        (ok true)
    )
)

;; Record a new loan for a borrower
(define-public (record-loan
    (borrower principal)
    (principal-amount uint)
    (collateral-amount uint)
    (interest-rate uint)
    (duration-blocks uint)
)
    (let
        (
            (loan-id (var-get next-loan-id))
            (borrower-profile (unwrap! (map-get? borrower-profiles borrower) ERR-BORROWER-NOT-FOUND))
            (current-loans (default-to (list) (map-get? borrower-loans borrower)))
            (collateral-ratio (if (> principal-amount u0)
                                  (/ (* collateral-amount u100) principal-amount)
                                  u0))
        )
        (asserts! (or (is-eq tx-sender CONTRACT-OWNER)
                      (is-authorized-oracle tx-sender)
                      (is-authorized-protocol tx-sender)) ERR-NOT-AUTHORIZED)
        (asserts! (> principal-amount u0) ERR-INVALID-AMOUNT)

        ;; Create loan record
        (map-set loans loan-id
            {
                borrower: borrower,
                principal-amount: principal-amount,
                collateral-amount: collateral-amount,
                collateral-ratio: collateral-ratio,
                interest-rate: interest-rate,
                start-block: stacks-block-height,
                due-block: (+ stacks-block-height duration-blocks),
                status: LOAN-STATUS-ACTIVE,
                amount-repaid: u0,
                lending-protocol: tx-sender
            }
        )

        ;; Update borrower profile
        (map-set borrower-profiles borrower
            (merge borrower-profile {
                total-loans: (+ (get total-loans borrower-profile) u1),
                total-borrowed: (+ (get total-borrowed borrower-profile) principal-amount),
                total-collateral-deposited: (+ (get total-collateral-deposited borrower-profile) collateral-amount),
                last-activity-block: stacks-block-height
            })
        )

        ;; Add loan to borrower's loan list
        (map-set borrower-loans borrower (unwrap-panic (as-max-len? (append current-loans loan-id) u20)))

        ;; Update counters
        (var-set next-loan-id (+ loan-id u1))
        (var-set total-loans (+ (var-get total-loans) u1))

        (ok loan-id)
    )
)

;; Record a loan repayment
(define-public (record-repayment (loan-id uint) (amount uint) (is-full-repayment bool))
    (let
        (
            (loan (unwrap! (map-get? loans loan-id) ERR-LOAN-NOT-FOUND))
            (borrower (get borrower loan))
            (borrower-profile (unwrap! (map-get? borrower-profiles borrower) ERR-BORROWER-NOT-FOUND))
            (is-on-time (<= stacks-block-height (get due-block loan)))
            (new-amount-repaid (+ (get amount-repaid loan) amount))
        )
        (asserts! (or (is-eq tx-sender CONTRACT-OWNER)
                      (is-authorized-oracle tx-sender)
                      (is-authorized-protocol tx-sender)) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status loan) LOAN-STATUS-ACTIVE) ERR-LOAN-NOT-ACTIVE)
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)

        (if is-full-repayment
            (begin
                ;; Update loan status to repaid
                (map-set loans loan-id (merge loan {
                    status: LOAN-STATUS-REPAID,
                    amount-repaid: new-amount-repaid
                }))

                ;; Calculate score adjustment
                (let
                    (
                        (score-bonus (if is-on-time
                                        (+ REPAYMENT-BONUS ON-TIME-BONUS)
                                        (if (> REPAYMENT-BONUS LATE-PAYMENT-PENALTY)
                                            (- REPAYMENT-BONUS LATE-PAYMENT-PENALTY)
                                            u0)))
                        (new-score (calculate-new-score (get credit-score borrower-profile) score-bonus true))
                        (new-late-payments (if is-on-time
                                              (get late-payments borrower-profile)
                                              (+ (get late-payments borrower-profile) u1)))
                    )
                    ;; Update borrower profile
                    (map-set borrower-profiles borrower
                        (merge borrower-profile {
                            credit-score: new-score,
                            successful-repayments: (+ (get successful-repayments borrower-profile) u1),
                            late-payments: new-late-payments,
                            total-repaid: (+ (get total-repaid borrower-profile) new-amount-repaid),
                            last-activity-block: stacks-block-height
                        })
                    )
                )
            )
            ;; Partial repayment - just update amount
            (map-set loans loan-id (merge loan {
                amount-repaid: new-amount-repaid
            }))
        )

        (ok true)
    )
)

;; Record a loan default
(define-public (record-default (loan-id uint))
    (let
        (
            (loan (unwrap! (map-get? loans loan-id) ERR-LOAN-NOT-FOUND))
            (borrower (get borrower loan))
            (borrower-profile (unwrap! (map-get? borrower-profiles borrower) ERR-BORROWER-NOT-FOUND))
            (new-score (calculate-new-score (get credit-score borrower-profile) DEFAULT-PENALTY false))
        )
        (asserts! (or (is-eq tx-sender CONTRACT-OWNER)
                      (is-authorized-oracle tx-sender)
                      (is-authorized-protocol tx-sender)) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status loan) LOAN-STATUS-ACTIVE) ERR-LOAN-NOT-ACTIVE)

        ;; Update loan status
        (map-set loans loan-id (merge loan {
            status: LOAN-STATUS-DEFAULTED
        }))

        ;; Update borrower profile with penalty
        (map-set borrower-profiles borrower
            (merge borrower-profile {
                credit-score: new-score,
                defaults: (+ (get defaults borrower-profile) u1),
                last-activity-block: stacks-block-height
            })
        )

        (ok true)
    )
)

;; Record a collateral liquidation
(define-public (record-liquidation (loan-id uint) (liquidation-amount uint))
    (let
        (
            (loan (unwrap! (map-get? loans loan-id) ERR-LOAN-NOT-FOUND))
            (borrower (get borrower loan))
            (borrower-profile (unwrap! (map-get? borrower-profiles borrower) ERR-BORROWER-NOT-FOUND))
            (new-score (calculate-new-score (get credit-score borrower-profile) LIQUIDATION-PENALTY false))
        )
        (asserts! (or (is-eq tx-sender CONTRACT-OWNER)
                      (is-authorized-oracle tx-sender)
                      (is-authorized-protocol tx-sender)) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status loan) LOAN-STATUS-ACTIVE) ERR-LOAN-NOT-ACTIVE)

        ;; Update loan status
        (map-set loans loan-id (merge loan {
            status: LOAN-STATUS-LIQUIDATED,
            amount-repaid: (+ (get amount-repaid loan) liquidation-amount)
        }))

        ;; Update borrower profile
        (map-set borrower-profiles borrower
            (merge borrower-profile {
                credit-score: new-score,
                last-activity-block: stacks-block-height
            })
        )

        (ok true)
    )
)

;; Manually adjust credit score (owner/oracle only)
(define-public (adjust-credit-score (borrower principal) (adjustment int) (is-positive bool))
    (let
        (
            (borrower-profile (unwrap! (map-get? borrower-profiles borrower) ERR-BORROWER-NOT-FOUND))
            (abs-adjustment (to-uint (if (< adjustment 0) (* adjustment -1) adjustment)))
            (new-score (calculate-new-score (get credit-score borrower-profile) abs-adjustment is-positive))
        )
        (asserts! (or (is-eq tx-sender CONTRACT-OWNER) (is-authorized-oracle tx-sender)) ERR-NOT-AUTHORIZED)

        (map-set borrower-profiles borrower
            (merge borrower-profile {
                credit-score: new-score,
                last-activity-block: stacks-block-height
            })
        )

        (ok new-score)
    )
)

;; Add authorized oracle
(define-public (add-oracle (oracle principal))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (map-set authorized-oracles oracle true)
        (ok true)
    )
)

;; Remove authorized oracle
(define-public (remove-oracle (oracle principal))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (map-set authorized-oracles oracle false)
        (ok true)
    )
)

;; Add authorized lending protocol
(define-public (add-protocol (protocol principal))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (map-set authorized-protocols protocol true)
        (ok true)
    )
)

;; Remove authorized lending protocol
(define-public (remove-protocol (protocol principal))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (map-set authorized-protocols protocol false)
        (ok true)
    )
)

;; Deactivate a borrower profile
(define-public (deactivate-borrower (borrower principal))
    (let
        (
            (borrower-profile (unwrap! (map-get? borrower-profiles borrower) ERR-BORROWER-NOT-FOUND))
        )
        (asserts! (or (is-eq tx-sender CONTRACT-OWNER) (is-authorized-oracle tx-sender)) ERR-NOT-AUTHORIZED)

        (map-set borrower-profiles borrower
            (merge borrower-profile {
                is-active: false,
                last-activity-block: stacks-block-height
            })
        )
        (ok true)
    )
)

;; Reactivate a borrower profile
(define-public (reactivate-borrower (borrower principal))
    (let
        (
            (borrower-profile (unwrap! (map-get? borrower-profiles borrower) ERR-BORROWER-NOT-FOUND))
        )
        (asserts! (or (is-eq tx-sender CONTRACT-OWNER) (is-authorized-oracle tx-sender)) ERR-NOT-AUTHORIZED)

        (map-set borrower-profiles borrower
            (merge borrower-profile {
                is-active: true,
                last-activity-block: stacks-block-height
            })
        )
        (ok true)
    )
)

;; read only functions

;; Get borrower's full credit profile
(define-read-only (get-borrower-profile (borrower principal))
    (map-get? borrower-profiles borrower)
)

;; Get borrower's credit score only
(define-read-only (get-credit-score (borrower principal))
    (match (map-get? borrower-profiles borrower)
        profile (some (get credit-score profile))
        none
    )
)

;; Get loan details
(define-read-only (get-loan (loan-id uint))
    (map-get? loans loan-id)
)

;; Get borrower's loan history
(define-read-only (get-borrower-loans (borrower principal))
    (default-to (list) (map-get? borrower-loans borrower))
)

;; Check if an address is an authorized oracle
(define-read-only (is-authorized-oracle (oracle principal))
    (default-to false (map-get? authorized-oracles oracle))
)

;; Check if an address is an authorized protocol
(define-read-only (is-authorized-protocol (protocol principal))
    (default-to false (map-get? authorized-protocols protocol))
)

;; Get total number of registered borrowers
(define-read-only (get-total-borrowers)
    (var-get total-borrowers)
)

;; Get total number of loans
(define-read-only (get-total-loans)
    (var-get total-loans)
)

;; Get next loan ID
(define-read-only (get-next-loan-id)
    (var-get next-loan-id)
)

;; Calculate credit tier based on score
(define-read-only (get-credit-tier (score uint))
    (if (>= score u750)
        "EXCELLENT"
        (if (>= score u700)
            "GOOD"
            (if (>= score u650)
                "FAIR"
                (if (>= score u550)
                    "POOR"
                    "VERY_POOR"
                )
            )
        )
    )
)

;; Get borrower's credit tier
(define-read-only (get-borrower-tier (borrower principal))
    (match (map-get? borrower-profiles borrower)
        profile (some (get-credit-tier (get credit-score profile)))
        none
    )
)

;; Calculate repayment rate for a borrower
(define-read-only (get-repayment-rate (borrower principal))
    (match (map-get? borrower-profiles borrower)
        profile
            (let
                (
                    (total (get total-loans profile))
                    (successful (get successful-repayments profile))
                )
                (if (> total u0)
                    (some (/ (* successful u100) total))
                    (some u0)
                )
            )
        none
    )
)

;; Check if a loan is overdue
(define-read-only (is-loan-overdue (loan-id uint))
    (match (map-get? loans loan-id)
        loan
            (and
                (is-eq (get status loan) LOAN-STATUS-ACTIVE)
                (> stacks-block-height (get due-block loan))
            )
        false
    )
)

;; Get loan status as string
(define-read-only (get-loan-status-string (loan-id uint))
    (match (map-get? loans loan-id)
        loan
            (let
                (
                    (status (get status loan))
                )
                (if (is-eq status LOAN-STATUS-ACTIVE)
                    (some "ACTIVE")
                    (if (is-eq status LOAN-STATUS-REPAID)
                        (some "REPAID")
                        (if (is-eq status LOAN-STATUS-DEFAULTED)
                            (some "DEFAULTED")
                            (if (is-eq status LOAN-STATUS-LIQUIDATED)
                                (some "LIQUIDATED")
                                (some "UNKNOWN")
                            )
                        )
                    )
                )
            )
        none
    )
)

;; Get contract owner
(define-read-only (get-contract-owner)
    CONTRACT-OWNER
)

;; private functions

;; Calculate new credit score with bounds checking
(define-private (calculate-new-score (current-score uint) (adjustment uint) (is-increase bool))
    (if is-increase
        (if (> (+ current-score adjustment) MAX-CREDIT-SCORE)
            MAX-CREDIT-SCORE
            (+ current-score adjustment)
        )
        (if (< current-score (+ MIN-CREDIT-SCORE adjustment))
            MIN-CREDIT-SCORE
            (- current-score adjustment)
        )
    )
)
