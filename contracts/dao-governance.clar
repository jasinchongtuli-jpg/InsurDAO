;; InsurDAO Governance Contract
;; Manages DAO voting and governance for insurance claim decisions and protocol parameters

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_INVALID_PROPOSAL (err u201))
(define-constant ERR_PROPOSAL_NOT_FOUND (err u202))
(define-constant ERR_VOTING_CLOSED (err u203))
(define-constant ERR_ALREADY_VOTED (err u204))
(define-constant ERR_INSUFFICIENT_STAKE (err u205))
(define-constant ERR_PROPOSAL_ACTIVE (err u206))
(define-constant ERR_QUORUM_NOT_MET (err u207))
(define-constant ERR_NOT_MEMBER (err u208))
(define-constant ERR_PROPOSAL_EXECUTED (err u209))

;; Governance configuration constants
(define-constant MIN_PROPOSAL_STAKE u5000000) ;; 5 STX minimum stake to create proposal
(define-constant VOTING_PERIOD u2016) ;; 14 days in blocks (~10 min blocks)
(define-constant EXECUTION_DELAY u144) ;; 1 day delay before execution
(define-constant QUORUM_THRESHOLD u30) ;; 30% participation required
(define-constant APPROVAL_THRESHOLD u51) ;; 51% approval required

;; Data Variables
(define-data-var proposal-counter uint u0)
(define-data-var total-members uint u0)
(define-data-var total-stake uint u0)

;; Data Maps

;; DAO Member information
(define-map dao-members
    { member: principal }
    {
        stake: uint,
        voting-weight: uint,
        proposals-created: uint,
        votes-cast: uint,
        reputation-score: uint,
        joined-at: uint,
        is-active: bool
    }
)

;; Governance proposals
(define-map proposals
    { proposal-id: uint }
    {
        proposer: principal,
        title: (string-ascii 128),
        description: (string-ascii 1024),
        proposal-type: (string-ascii 32), ;; "claim", "parameter", "pool", "emergency"
        target-contract: (optional principal),
        target-function: (string-ascii 64),
        parameters: (string-ascii 512),
        votes-for: uint,
        votes-against: uint,
        total-votes: uint,
        voting-deadline: uint,
        execution-deadline: uint,
        status: (string-ascii 20), ;; "active", "passed", "rejected", "executed", "expired"
        created-at: uint
    }
)

;; Individual votes on proposals
(define-map votes
    { proposal-id: uint, voter: principal }
    {
        vote: bool, ;; true = for, false = against
        voting-weight: uint,
        timestamp: uint
    }
)

;; Member delegation (for future use)
(define-map delegations
    { delegator: principal }
    { delegate: principal, delegated-weight: uint }
)

;; Proposal execution tracking
(define-map executions
    { proposal-id: uint }
    {
        executed-by: principal,
        executed-at: uint,
        execution-result: bool,
        execution-details: (string-ascii 256)
    }
)

;; Read-only functions

;; Get member information
(define-read-only (get-member-info (member principal))
    (map-get? dao-members { member: member })
)

;; Get proposal information
(define-read-only (get-proposal-info (proposal-id uint))
    (map-get? proposals { proposal-id: proposal-id })
)

;; Get vote information
(define-read-only (get-vote-info (proposal-id uint) (voter principal))
    (map-get? votes { proposal-id: proposal-id, voter: voter })
)

;; Calculate voting weight for member
(define-read-only (calculate-voting-weight (member principal))
    (let (
        (member-info (unwrap! (get-member-info member) u0))
        (stake (get stake member-info))
        (reputation (get reputation-score member-info))
        (participation (get votes-cast member-info))
        (total-stake-current (var-get total-stake))
    )
        (if (> total-stake-current u0)
            (let (
                (stake-weight (/ (* stake u60) total-stake-current))
                (participation-weight (if (<= (/ participation u10) u30) 
                                         (/ participation u10) 
                                         u30))
                (reputation-weight (if (<= (/ reputation u10) u10) 
                                      (/ reputation u10) 
                                      u10))
            )
                (+ stake-weight (+ participation-weight reputation-weight))
            )
            u0
        )
    )
)

;; Check if proposal has reached quorum
(define-read-only (has-quorum (proposal-id uint))
    (let (
        (proposal-info (unwrap! (get-proposal-info proposal-id) false))
        (total-votes (get total-votes proposal-info))
        (total-members-current (var-get total-members))
        (required-quorum (/ (* total-members-current QUORUM_THRESHOLD) u100))
    )
        (>= total-votes required-quorum)
    )
)

;; Check if proposal is approved
(define-read-only (is-proposal-approved (proposal-id uint))
    (let (
        (proposal-info (unwrap! (get-proposal-info proposal-id) false))
        (votes-for (get votes-for proposal-info))
        (votes-against (get votes-against proposal-info))
        (total-votes (get total-votes proposal-info))
        (approval-threshold-votes (/ (* total-votes APPROVAL_THRESHOLD) u100))
    )
        (and 
            (has-quorum proposal-id)
            (>= votes-for approval-threshold-votes)
        )
    )
)

;; Get DAO statistics
(define-read-only (get-dao-stats)
    {
        total-members: (var-get total-members),
        total-stake: (var-get total-stake),
        total-proposals: (var-get proposal-counter)
    }
)

;; Check if member can create proposals
(define-read-only (can-create-proposal (member principal))
    (match (get-member-info member)
        member-info (and 
                        (get is-active member-info)
                        (>= (get stake member-info) MIN_PROPOSAL_STAKE))
        false
    )
)

;; Public functions

;; Register as DAO member
(define-public (register-member (initial-stake uint))
    (let (
        (member tx-sender)
        (existing-member (get-member-info member))
    )
        (asserts! (>= initial-stake MIN_PROPOSAL_STAKE) ERR_INSUFFICIENT_STAKE)
        (asserts! (is-none existing-member) ERR_UNAUTHORIZED)
        
        ;; Transfer stake to contract
        (try! (stx-transfer? initial-stake tx-sender (as-contract tx-sender)))
        
        ;; Create member record
        (map-set dao-members
            { member: member }
            {
                stake: initial-stake,
                voting-weight: (calculate-voting-weight member),
                proposals-created: u0,
                votes-cast: u0,
                reputation-score: u100, ;; Start with base reputation
                joined-at: stacks-block-height,
                is-active: true
            }
        )
        
        ;; Update totals
        (var-set total-members (+ (var-get total-members) u1))
        (var-set total-stake (+ (var-get total-stake) initial-stake))
        
        (ok true)
    )
)

;; Add stake to existing membership
(define-public (add-stake (additional-stake uint))
    (let (
        (member tx-sender)
        (member-info (unwrap! (get-member-info member) ERR_NOT_MEMBER))
    )
        (asserts! (> additional-stake u0) ERR_INVALID_PROPOSAL)
        (asserts! (get is-active member-info) ERR_NOT_MEMBER)
        
        ;; Transfer additional stake
        (try! (stx-transfer? additional-stake tx-sender (as-contract tx-sender)))
        
        ;; Update member record
        (map-set dao-members
            { member: member }
            (merge member-info {
                stake: (+ (get stake member-info) additional-stake),
                voting-weight: (calculate-voting-weight member)
            })
        )
        
        ;; Update total stake
        (var-set total-stake (+ (var-get total-stake) additional-stake))
        
        (ok true)
    )
)

;; Create a governance proposal
(define-public (create-proposal 
                    (title (string-ascii 128)) 
                    (description (string-ascii 1024))
                    (proposal-type (string-ascii 32))
                    (target-function (string-ascii 64))
                    (parameters (string-ascii 512)))
    (let (
        (proposer tx-sender)
        (proposal-id (+ (var-get proposal-counter) u1))
        (member-info (unwrap! (get-member-info proposer) ERR_NOT_MEMBER))
    )
        (asserts! (can-create-proposal proposer) ERR_INSUFFICIENT_STAKE)
        (asserts! (get is-active member-info) ERR_NOT_MEMBER)
        
        ;; Create proposal record
        (map-set proposals
            { proposal-id: proposal-id }
            {
                proposer: proposer,
                title: title,
                description: description,
                proposal-type: proposal-type,
                target-contract: none,
                target-function: target-function,
                parameters: parameters,
                votes-for: u0,
                votes-against: u0,
                total-votes: u0,
                voting-deadline: (+ stacks-block-height VOTING_PERIOD),
                execution-deadline: (+ stacks-block-height (+ VOTING_PERIOD EXECUTION_DELAY)),
                status: "active",
                created-at: stacks-block-height
            }
        )
        
        ;; Update member proposal count
        (map-set dao-members
            { member: proposer }
            (merge member-info {
                proposals-created: (+ (get proposals-created member-info) u1)
            })
        )
        
        ;; Update proposal counter
        (var-set proposal-counter proposal-id)
        
        (ok proposal-id)
    )
)

;; Vote on a proposal
(define-public (vote-on-proposal (proposal-id uint) (vote bool))
    (let (
        (voter tx-sender)
        (proposal-info (unwrap! (get-proposal-info proposal-id) ERR_PROPOSAL_NOT_FOUND))
        (member-info (unwrap! (get-member-info voter) ERR_NOT_MEMBER))
        (voting-weight (calculate-voting-weight voter))
        (existing-vote (get-vote-info proposal-id voter))
    )
        (asserts! (is-eq (get status proposal-info) "active") ERR_VOTING_CLOSED)
        (asserts! (<= stacks-block-height (get voting-deadline proposal-info)) ERR_VOTING_CLOSED)
        (asserts! (get is-active member-info) ERR_NOT_MEMBER)
        (asserts! (is-none existing-vote) ERR_ALREADY_VOTED)
        (asserts! (> voting-weight u0) ERR_INSUFFICIENT_STAKE)
        
        ;; Record vote
        (map-set votes
            { proposal-id: proposal-id, voter: voter }
            {
                vote: vote,
                voting-weight: voting-weight,
                timestamp: stacks-block-height
            }
        )
        
        ;; Update proposal vote counts
        (if vote
            (map-set proposals
                { proposal-id: proposal-id }
                (merge proposal-info {
                    votes-for: (+ (get votes-for proposal-info) voting-weight),
                    total-votes: (+ (get total-votes proposal-info) voting-weight)
                })
            )
            (map-set proposals
                { proposal-id: proposal-id }
                (merge proposal-info {
                    votes-against: (+ (get votes-against proposal-info) voting-weight),
                    total-votes: (+ (get total-votes proposal-info) voting-weight)
                })
            )
        )
        
        ;; Update member vote count and reputation
        (map-set dao-members
            { member: voter }
            (merge member-info {
                votes-cast: (+ (get votes-cast member-info) u1),
                reputation-score: (+ (get reputation-score member-info) u1)
            })
        )
        
        (ok true)
    )
)

;; Finalize proposal after voting period
(define-public (finalize-proposal (proposal-id uint))
    (let (
        (proposal-info (unwrap! (get-proposal-info proposal-id) ERR_PROPOSAL_NOT_FOUND))
        (is-approved (is-proposal-approved proposal-id))
        (has-quorum-met (has-quorum proposal-id))
    )
        (asserts! (is-eq (get status proposal-info) "active") ERR_PROPOSAL_EXECUTED)
        (asserts! (> stacks-block-height (get voting-deadline proposal-info)) ERR_VOTING_CLOSED)
        
        ;; Determine final status
        (let (
            (final-status (if (and is-approved has-quorum-met) "passed" "rejected"))
        )
            ;; Update proposal status
            (map-set proposals
                { proposal-id: proposal-id }
                (merge proposal-info { status: final-status })
            )
            
            (ok is-approved)
        )
    )
)

;; Execute approved proposal
(define-public (execute-proposal (proposal-id uint))
    (let (
        (proposal-info (unwrap! (get-proposal-info proposal-id) ERR_PROPOSAL_NOT_FOUND))
        (executor tx-sender)
    )
        (asserts! (is-eq (get status proposal-info) "passed") ERR_INVALID_PROPOSAL)
        (asserts! (> stacks-block-height (get execution-deadline proposal-info)) ERR_VOTING_CLOSED)
        
        ;; Record execution
        (map-set executions
            { proposal-id: proposal-id }
            {
                executed-by: executor,
                executed-at: stacks-block-height,
                execution-result: true,
                execution-details: "Proposal executed successfully"
            }
        )
        
        ;; Update proposal status
        (map-set proposals
            { proposal-id: proposal-id }
            (merge proposal-info { status: "executed" })
        )
        
        ;; Update executor reputation
        (match (get-member-info executor)
            member-data (
                map-set dao-members
                    { member: executor }
                    (merge member-data {
                        reputation-score: (+ (get reputation-score member-data) u5)
                    })
            )
            true ;; Non-member executed - no reputation update
        )
        
        (ok true)
    )
)

;; Emergency pause function (only for contract owner initially)
(define-public (emergency-pause-member (member principal))
    (let (
        (member-info (unwrap! (get-member-info member) ERR_NOT_MEMBER))
    )
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        
        ;; Deactivate member
        (map-set dao-members
            { member: member }
            (merge member-info { is-active: false })
        )
        
        (ok true)
    )
)

;; Get current proposal status with detailed info
(define-read-only (get-proposal-status (proposal-id uint))
    (let (
        (proposal-info (unwrap! (get-proposal-info proposal-id) none))
    )
        (some {
            status: (get status proposal-info),
            votes-for: (get votes-for proposal-info),
            votes-against: (get votes-against proposal-info),
            total-votes: (get total-votes proposal-info),
            has-quorum: (has-quorum proposal-id),
            is-approved: (is-proposal-approved proposal-id),
            voting-deadline: (get voting-deadline proposal-info),
            execution-deadline: (get execution-deadline proposal-info)
        })
    )
)

;; title: dao-governance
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

