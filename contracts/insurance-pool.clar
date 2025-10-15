;; InsurDAO Insurance Pool Contract
;; Manages community-based business insurance pools with risk sharing

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INVALID_AMOUNT (err u101))
(define-constant ERR_POOL_NOT_FOUND (err u102))
(define-constant ERR_INSUFFICIENT_FUNDS (err u103))
(define-constant ERR_CLAIM_NOT_FOUND (err u104))
(define-constant ERR_CLAIM_ALREADY_PROCESSED (err u105))
(define-constant ERR_NOT_POOL_MEMBER (err u106))
(define-constant ERR_MINIMUM_STAKE_NOT_MET (err u107))
(define-constant ERR_POOL_PAUSED (err u108))

;; Pool configuration constants
(define-constant MIN_POOL_CONTRIBUTION u1000000) ;; 1 STX minimum
(define-constant MAX_CLAIM_AMOUNT u100000000) ;; 100 STX maximum
(define-constant RESERVE_RATIO u20) ;; 20% reserve requirement
(define-constant MANAGEMENT_FEE u10) ;; 10% management fee
(define-constant CLAIM_REVIEW_PERIOD u1008) ;; 7 days in blocks

;; Data Variables
(define-data-var pool-counter uint u0)
(define-data-var claim-counter uint u0)
(define-data-var protocol-fee-balance uint u0)

;; Data Maps

;; Pool information
(define-map pools
    { pool-id: uint }
    {
        name: (string-ascii 64),
        description: (string-ascii 256),
        creator: principal,
        total-funds: uint,
        reserve-funds: uint,
        active-claims: uint,
        member-count: uint,
        risk-factor: uint,
        is-active: bool,
        created-at: uint
    }
)

;; Pool member stakes and info
(define-map pool-members
    { pool-id: uint, member: principal }
    {
        stake: uint,
        premium-paid: uint,
        coverage-amount: uint,
        joined-at: uint,
        claims-filed: uint,
        is-active: bool
    }
)

;; Insurance claims
(define-map claims
    { claim-id: uint }
    {
        pool-id: uint,
        claimant: principal,
        amount: uint,
        description: (string-ascii 512),
        evidence-hash: (string-ascii 64),
        status: (string-ascii 20), ;; "pending", "approved", "rejected", "paid"
        votes-for: uint,
        votes-against: uint,
        submitted-at: uint,
        review-deadline: uint
    }
)

;; Claim votes tracking
(define-map claim-votes
    { claim-id: uint, voter: principal }
    { vote: bool, weight: uint }
)

;; Pool contribution history
(define-map contributions
    { pool-id: uint, contributor: principal, block-height: uint }
    { amount: uint, type: (string-ascii 20) }
)

;; Read-only functions

;; Get pool information
(define-read-only (get-pool-info (pool-id uint))
    (map-get? pools { pool-id: pool-id })
)

;; Get member information for a pool
(define-read-only (get-member-info (pool-id uint) (member principal))
    (map-get? pool-members { pool-id: pool-id, member: member })
)

;; Get claim information
(define-read-only (get-claim-info (claim-id uint))
    (map-get? claims { claim-id: claim-id })
)

;; Calculate member voting weight
(define-read-only (calculate-voting-weight (pool-id uint) (member principal))
    (let (
        (member-info (unwrap! (get-member-info pool-id member) u0))
        (stake (get stake member-info))
        (pool-info (unwrap! (get-pool-info pool-id) u0))
        (total-funds (get total-funds pool-info))
    )
        (if (> total-funds u0)
            (/ (* stake u100) total-funds)
            u0
        )
    )
)

;; Calculate required premium for coverage
(define-read-only (calculate-premium (pool-id uint) (coverage-amount uint))
    (let (
        (pool-info (unwrap! (get-pool-info pool-id) u0))
        (risk-factor (get risk-factor pool-info))
        (base-premium (/ (* coverage-amount risk-factor) u100))
        (management-fee-amount (/ (* base-premium MANAGEMENT_FEE) u100))
    )
        (+ base-premium management-fee-amount)
    )
)

;; Get total protocol fees collected
(define-read-only (get-protocol-fees)
    (var-get protocol-fee-balance)
)

;; Check if address is pool member
(define-read-only (is-pool-member (pool-id uint) (member principal))
    (is-some (get-member-info pool-id member))
)

;; Public functions

;; Create a new insurance pool
(define-public (create-pool (name (string-ascii 64)) (description (string-ascii 256)) (risk-factor uint) (initial-contribution uint))
    (let (
        (pool-id (+ (var-get pool-counter) u1))
        (creator tx-sender)
    )
        (asserts! (>= initial-contribution MIN_POOL_CONTRIBUTION) ERR_INVALID_AMOUNT)
        (asserts! (and (> risk-factor u0) (<= risk-factor u100)) ERR_INVALID_AMOUNT)
        
        ;; Transfer initial contribution
        (try! (stx-transfer? initial-contribution tx-sender (as-contract tx-sender)))
        
        ;; Create pool record
        (map-set pools
            { pool-id: pool-id }
            {
                name: name,
                description: description,
                creator: creator,
                total-funds: initial-contribution,
                reserve-funds: (/ (* initial-contribution RESERVE_RATIO) u100),
                active-claims: u0,
                member-count: u1,
                risk-factor: risk-factor,
                is-active: true,
                created-at: stacks-block-height
            }
        )
        
        ;; Add creator as first member
        (map-set pool-members
            { pool-id: pool-id, member: creator }
            {
                stake: initial-contribution,
                premium-paid: u0,
                coverage-amount: u0,
                joined-at: stacks-block-height,
                claims-filed: u0,
                is-active: true
            }
        )
        
        ;; Record contribution
        (map-set contributions
            { pool-id: pool-id, contributor: creator, block-height: stacks-block-height }
            { amount: initial-contribution, type: "creation" }
        )
        
        ;; Update counter
        (var-set pool-counter pool-id)
        
        (ok pool-id)
    )
)

;; Join an existing pool as contributor
(define-public (contribute-to-pool (pool-id uint) (amount uint))
    (let (
        (pool-info (unwrap! (get-pool-info pool-id) ERR_POOL_NOT_FOUND))
        (contributor tx-sender)
        (existing-member (get-member-info pool-id contributor))
    )
        (asserts! (get is-active pool-info) ERR_POOL_PAUSED)
        (asserts! (>= amount MIN_POOL_CONTRIBUTION) ERR_INVALID_AMOUNT)
        
        ;; Transfer contribution
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
        
        ;; Update pool totals
        (map-set pools
            { pool-id: pool-id }
            (merge pool-info {
                total-funds: (+ (get total-funds pool-info) amount),
                reserve-funds: (+ (get reserve-funds pool-info) (/ (* amount RESERVE_RATIO) u100)),
                member-count: (if (is-none existing-member) 
                                 (+ (get member-count pool-info) u1) 
                                 (get member-count pool-info))
            })
        )
        
        ;; Update or create member record
        (match existing-member
            member-data (
                map-set pool-members
                    { pool-id: pool-id, member: contributor }
                    (merge member-data {
                        stake: (+ (get stake member-data) amount),
                        is-active: true
                    })
            )
            (
                map-set pool-members
                    { pool-id: pool-id, member: contributor }
                    {
                        stake: amount,
                        premium-paid: u0,
                        coverage-amount: u0,
                        joined-at: stacks-block-height,
                        claims-filed: u0,
                        is-active: true
                    }
            )
        )
        
        ;; Record contribution
        (map-set contributions
            { pool-id: pool-id, contributor: contributor, block-height: stacks-block-height }
            { amount: amount, type: "contribution" }
        )
        
        (ok true)
    )
)

;; Purchase insurance coverage
(define-public (purchase-coverage (pool-id uint) (coverage-amount uint))
    (let (
        (pool-info (unwrap! (get-pool-info pool-id) ERR_POOL_NOT_FOUND))
        (member-info (unwrap! (get-member-info pool-id tx-sender) ERR_NOT_POOL_MEMBER))
        (premium (calculate-premium pool-id coverage-amount))
        (management-fee (/ (* premium MANAGEMENT_FEE) u100))
    )
        (asserts! (get is-active pool-info) ERR_POOL_PAUSED)
        (asserts! (> coverage-amount u0) ERR_INVALID_AMOUNT)
        (asserts! (<= coverage-amount MAX_CLAIM_AMOUNT) ERR_INVALID_AMOUNT)
        (asserts! (>= (get stake member-info) premium) ERR_INSUFFICIENT_FUNDS)
        
        ;; Transfer premium
        (try! (stx-transfer? premium tx-sender (as-contract tx-sender)))
        
        ;; Update member coverage
        (map-set pool-members
            { pool-id: pool-id, member: tx-sender }
            (merge member-info {
                premium-paid: (+ (get premium-paid member-info) premium),
                coverage-amount: coverage-amount
            })
        )
        
        ;; Update pool funds
        (map-set pools
            { pool-id: pool-id }
            (merge pool-info {
                total-funds: (+ (get total-funds pool-info) (- premium management-fee))
            })
        )
        
        ;; Add management fee to protocol balance
        (var-set protocol-fee-balance (+ (var-get protocol-fee-balance) management-fee))
        
        ;; Record premium payment
        (map-set contributions
            { pool-id: pool-id, contributor: tx-sender, block-height: stacks-block-height }
            { amount: premium, type: "premium" }
        )
        
        (ok true)
    )
)

;; Submit an insurance claim
(define-public (submit-claim (pool-id uint) (amount uint) (description (string-ascii 512)) (evidence-hash (string-ascii 64)))
    (let (
        (pool-info (unwrap! (get-pool-info pool-id) ERR_POOL_NOT_FOUND))
        (member-info (unwrap! (get-member-info pool-id tx-sender) ERR_NOT_POOL_MEMBER))
        (claim-id (+ (var-get claim-counter) u1))
    )
        (asserts! (get is-active pool-info) ERR_POOL_PAUSED)
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (asserts! (<= amount (get coverage-amount member-info)) ERR_INVALID_AMOUNT)
        (asserts! (get is-active member-info) ERR_NOT_POOL_MEMBER)
        
        ;; Create claim record
        (map-set claims
            { claim-id: claim-id }
            {
                pool-id: pool-id,
                claimant: tx-sender,
                amount: amount,
                description: description,
                evidence-hash: evidence-hash,
                status: "pending",
                votes-for: u0,
                votes-against: u0,
                submitted-at: stacks-block-height,
                review-deadline: (+ stacks-block-height CLAIM_REVIEW_PERIOD)
            }
        )
        
        ;; Update pool active claims
        (map-set pools
            { pool-id: pool-id }
            (merge pool-info {
                active-claims: (+ (get active-claims pool-info) u1)
            })
        )
        
        ;; Update member claims filed
        (map-set pool-members
            { pool-id: pool-id, member: tx-sender }
            (merge member-info {
                claims-filed: (+ (get claims-filed member-info) u1)
            })
        )
        
        ;; Update claim counter
        (var-set claim-counter claim-id)
        
        (ok claim-id)
    )
)

;; Vote on a pending claim (simplified - in production would integrate with governance contract)
(define-public (vote-on-claim (claim-id uint) (approve bool))
    (let (
        (claim-info (unwrap! (get-claim-info claim-id) ERR_CLAIM_NOT_FOUND))
        (voter tx-sender)
        (voting-weight (calculate-voting-weight (get pool-id claim-info) voter))
    )
        (asserts! (is-eq (get status claim-info) "pending") ERR_CLAIM_ALREADY_PROCESSED)
        (asserts! (<= stacks-block-height (get review-deadline claim-info)) ERR_CLAIM_ALREADY_PROCESSED)
        (asserts! (> voting-weight u0) ERR_NOT_POOL_MEMBER)
        
        ;; Record vote
        (map-set claim-votes
            { claim-id: claim-id, voter: voter }
            { vote: approve, weight: voting-weight }
        )
        
        ;; Update claim vote totals
        (if approve
            (map-set claims
                { claim-id: claim-id }
                (merge claim-info {
                    votes-for: (+ (get votes-for claim-info) voting-weight)
                })
            )
            (map-set claims
                { claim-id: claim-id }
                (merge claim-info {
                    votes-against: (+ (get votes-against claim-info) voting-weight)
                })
            )
        )
        
        (ok true)
    )
)

;; Process claim after voting period (simplified - in production would be called by governance)
(define-public (process-claim (claim-id uint))
    (let (
        (claim-info (unwrap! (get-claim-info claim-id) ERR_CLAIM_NOT_FOUND))
        (pool-info (unwrap! (get-pool-info (get pool-id claim-info)) ERR_POOL_NOT_FOUND))
        (votes-for (get votes-for claim-info))
        (votes-against (get votes-against claim-info))
        (claim-approved (> votes-for votes-against))
    )
        (asserts! (is-eq (get status claim-info) "pending") ERR_CLAIM_ALREADY_PROCESSED)
        (asserts! (> stacks-block-height (get review-deadline claim-info)) ERR_CLAIM_ALREADY_PROCESSED)
        
        (if claim-approved
            (begin
                ;; Check if pool has sufficient funds
                (asserts! (>= (- (get total-funds pool-info) (get reserve-funds pool-info)) 
                             (get amount claim-info)) ERR_INSUFFICIENT_FUNDS)
                
                ;; Pay out claim
                (try! (as-contract (stx-transfer? (get amount claim-info) tx-sender (get claimant claim-info))))
                
                ;; Update claim status
                (map-set claims
                    { claim-id: claim-id }
                    (merge claim-info { status: "paid" })
                )
                
                ;; Update pool funds
                (map-set pools
                    { pool-id: (get pool-id claim-info) }
                    (merge pool-info {
                        total-funds: (- (get total-funds pool-info) (get amount claim-info)),
                        active-claims: (- (get active-claims pool-info) u1)
                    })
                )
            )
            ;; Claim rejected
            (map-set claims
                { claim-id: claim-id }
                (merge claim-info { status: "rejected" })
            )
        )
        
        (ok claim-approved)
    )
)

;; title: insurance-pool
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

