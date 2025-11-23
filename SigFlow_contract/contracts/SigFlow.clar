;; title: SigFlow
;; version: 1.0.0
;; summary: Multisig signer reputation scoring system
;; description: A service that scores multisig signers on reliability and responsiveness,
;;              issuing reputation tokens used for decentralized key management.

;; traits
;;

;; token definitions
(define-fungible-token sigflow-reputation)

;; constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-SIGNER-NOT-FOUND (err u101))
(define-constant ERR-ALREADY-REGISTERED (err u102))
(define-constant ERR-INVALID-SCORE (err u103))
(define-constant ERR-INVALID-AMOUNT (err u104))
(define-constant ERR-SELF-RATING (err u105))
(define-constant ERR-NOT-REGISTERED (err u106))
(define-constant ERR-COOLDOWN-ACTIVE (err u107))

;; Scoring constants
(define-constant MAX-SCORE u100)
(define-constant MIN-SCORE u0)
(define-constant INITIAL-SCORE u50)
(define-constant INITIAL-REPUTATION-TOKENS u100)
(define-constant RATING-COOLDOWN u144) ;; ~24 hours in blocks

;; data vars
(define-data-var total-signers uint u0)
(define-data-var min-reputation-threshold uint u25)

;; data maps

;; Signer profile storing reputation data
(define-map signers
    principal
    {
        score: uint,
        total-signatures: uint,
        successful-signatures: uint,
        missed-signatures: uint,
        average-response-time: uint,
        registered-at: uint,
        last-activity: uint,
        is-active: bool
    }
)

;; Track ratings between signers to prevent spam
(define-map rating-history
    { rater: principal, rated: principal }
    { last-rating-block: uint, total-ratings: uint }
)

;; Multisig groups for key management
(define-map multisig-groups
    uint
    {
        name: (string-ascii 64),
        creator: principal,
        min-signers: uint,
        created-at: uint
    }
)

;; Group membership
(define-map group-members
    { group-id: uint, member: principal }
    { joined-at: uint, role: (string-ascii 20) }
)

(define-data-var next-group-id uint u1)

;; public functions

;; Register a new signer in the system
(define-public (register-signer)
    (let
        (
            (caller tx-sender)
        )
        (asserts! (is-none (map-get? signers caller)) ERR-ALREADY-REGISTERED)

        ;; Create signer profile
        (map-set signers caller {
            score: INITIAL-SCORE,
            total-signatures: u0,
            successful-signatures: u0,
            missed-signatures: u0,
            average-response-time: u0,
            registered-at: stacks-block-height,
            last-activity: stacks-block-height,
            is-active: true
        })

        ;; Mint initial reputation tokens
        (try! (ft-mint? sigflow-reputation INITIAL-REPUTATION-TOKENS caller))

        ;; Increment total signers
        (var-set total-signers (+ (var-get total-signers) u1))

        (ok true)
    )
)

;; Record a successful signature event
(define-public (record-signature (signer principal) (response-time uint))
    (let
        (
            (signer-data (unwrap! (map-get? signers signer) ERR-SIGNER-NOT-FOUND))
            (new-total (+ (get total-signatures signer-data) u1))
            (new-successful (+ (get successful-signatures signer-data) u1))
            (current-avg (get average-response-time signer-data))
            (new-avg (/ (+ (* current-avg (get total-signatures signer-data)) response-time) new-total))
            (score-boost (calculate-score-boost response-time))
            (new-score (min MAX-SCORE (+ (get score signer-data) score-boost)))
        )
        ;; Only contract owner or authorized callers can record signatures
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)

        ;; Update signer data
        (map-set signers signer (merge signer-data {
            score: new-score,
            total-signatures: new-total,
            successful-signatures: new-successful,
            average-response-time: new-avg,
            last-activity: stacks-block-height
        }))

        ;; Reward with reputation tokens based on performance
        (try! (ft-mint? sigflow-reputation score-boost signer))

        (ok new-score)
    )
)

;; Record a missed signature event
(define-public (record-missed-signature (signer principal))
    (let
        (
            (signer-data (unwrap! (map-get? signers signer) ERR-SIGNER-NOT-FOUND))
            (new-total (+ (get total-signatures signer-data) u1))
            (new-missed (+ (get missed-signatures signer-data) u1))
            (penalty u5)
            (current-score (get score signer-data))
            (new-score (if (>= current-score penalty)
                          (- current-score penalty)
                          MIN-SCORE))
        )
        ;; Only contract owner can record missed signatures
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)

        ;; Update signer data
        (map-set signers signer (merge signer-data {
            score: new-score,
            total-signatures: new-total,
            missed-signatures: new-missed,
            last-activity: stacks-block-height
        }))

        (ok new-score)
    )
)

;; Rate another signer (peer rating system)
(define-public (rate-signer (signer principal) (rating uint))
    (let
        (
            (rater tx-sender)
            (signer-data (unwrap! (map-get? signers signer) ERR-SIGNER-NOT-FOUND))
            (rater-data (unwrap! (map-get? signers rater) ERR-NOT-REGISTERED))
            (rating-record (default-to
                { last-rating-block: u0, total-ratings: u0 }
                (map-get? rating-history { rater: rater, rated: signer })))
            (blocks-since-last (- stacks-block-height (get last-rating-block rating-record)))
        )
        ;; Validations
        (asserts! (not (is-eq rater signer)) ERR-SELF-RATING)
        (asserts! (and (>= rating u1) (<= rating u10)) ERR-INVALID-SCORE)
        (asserts! (>= blocks-since-last RATING-COOLDOWN) ERR-COOLDOWN-ACTIVE)

        ;; Calculate score adjustment based on rating and rater's reputation
        (let
            (
                (rater-weight (/ (get score rater-data) u20)) ;; Higher rep = more weight
                (score-delta (if (> rating u5)
                                (min u3 (* (- rating u5) rater-weight))
                                (min u3 (* (- u5 rating) rater-weight))))
                (new-score (if (> rating u5)
                              (min MAX-SCORE (+ (get score signer-data) score-delta))
                              (if (>= (get score signer-data) score-delta)
                                  (- (get score signer-data) score-delta)
                                  MIN-SCORE)))
            )
            ;; Update signer score
            (map-set signers signer (merge signer-data {
                score: new-score,
                last-activity: stacks-block-height
            }))

            ;; Update rating history
            (map-set rating-history
                { rater: rater, rated: signer }
                {
                    last-rating-block: stacks-block-height,
                    total-ratings: (+ (get total-ratings rating-record) u1)
                })

            (ok new-score)
        )
    )
)

;; Create a new multisig group
(define-public (create-multisig-group (name (string-ascii 64)) (min-signers uint))
    (let
        (
            (caller tx-sender)
            (group-id (var-get next-group-id))
            (caller-data (unwrap! (map-get? signers caller) ERR-NOT-REGISTERED))
        )
        ;; Check caller has sufficient reputation
        (asserts! (>= (get score caller-data) (var-get min-reputation-threshold)) ERR-NOT-AUTHORIZED)
        (asserts! (>= min-signers u1) ERR-INVALID-AMOUNT)

        ;; Create the group
        (map-set multisig-groups group-id {
            name: name,
            creator: caller,
            min-signers: min-signers,
            created-at: stacks-block-height
        })

        ;; Add creator as first member
        (map-set group-members
            { group-id: group-id, member: caller }
            { joined-at: stacks-block-height, role: "admin" })

        ;; Increment group ID
        (var-set next-group-id (+ group-id u1))

        (ok group-id)
    )
)

;; Join a multisig group
(define-public (join-group (group-id uint))
    (let
        (
            (caller tx-sender)
            (caller-data (unwrap! (map-get? signers caller) ERR-NOT-REGISTERED))
        )
        ;; Check caller has minimum reputation
        (asserts! (>= (get score caller-data) (var-get min-reputation-threshold)) ERR-NOT-AUTHORIZED)

        ;; Add member to group
        (map-set group-members
            { group-id: group-id, member: caller }
            { joined-at: stacks-block-height, role: "member" })

        (ok true)
    )
)

;; Transfer reputation tokens
(define-public (transfer-reputation (amount uint) (recipient principal))
    (begin
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (try! (ft-transfer? sigflow-reputation amount tx-sender recipient))
        (ok true)
    )
)

;; Deactivate signer account
(define-public (deactivate-account)
    (let
        (
            (caller tx-sender)
            (signer-data (unwrap! (map-get? signers caller) ERR-NOT-REGISTERED))
        )
        (map-set signers caller (merge signer-data {
            is-active: false,
            last-activity: stacks-block-height
        }))
        (ok true)
    )
)

;; Reactivate signer account
(define-public (reactivate-account)
    (let
        (
            (caller tx-sender)
            (signer-data (unwrap! (map-get? signers caller) ERR-NOT-REGISTERED))
        )
        (map-set signers caller (merge signer-data {
            is-active: true,
            last-activity: stacks-block-height
        }))
        (ok true)
    )
)

;; Admin function to update minimum reputation threshold
(define-public (set-min-reputation-threshold (new-threshold uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (asserts! (<= new-threshold MAX-SCORE) ERR-INVALID-SCORE)
        (var-set min-reputation-threshold new-threshold)
        (ok true)
    )
)

;; read only functions

;; Get signer profile
(define-read-only (get-signer (signer principal))
    (map-get? signers signer)
)

;; Get signer score
(define-read-only (get-signer-score (signer principal))
    (match (map-get? signers signer)
        signer-data (ok (get score signer-data))
        ERR-SIGNER-NOT-FOUND
    )
)

;; Get signer reliability percentage
(define-read-only (get-reliability (signer principal))
    (match (map-get? signers signer)
        signer-data
            (let
                (
                    (total (get total-signatures signer-data))
                    (successful (get successful-signatures signer-data))
                )
                (ok (if (> total u0)
                       (/ (* successful u100) total)
                       u100))
            )
        ERR-SIGNER-NOT-FOUND
    )
)

;; Check if signer meets minimum reputation for key management
(define-read-only (is-eligible-for-key-management (signer principal))
    (match (map-get? signers signer)
        signer-data
            (ok (and
                (get is-active signer-data)
                (>= (get score signer-data) (var-get min-reputation-threshold))))
        ERR-SIGNER-NOT-FOUND
    )
)

;; Get total registered signers
(define-read-only (get-total-signers)
    (ok (var-get total-signers))
)

;; Get reputation token balance
(define-read-only (get-reputation-balance (account principal))
    (ok (ft-get-balance sigflow-reputation account))
)

;; Get total reputation token supply
(define-read-only (get-total-reputation-supply)
    (ok (ft-get-supply sigflow-reputation))
)

;; Get multisig group details
(define-read-only (get-multisig-group (group-id uint))
    (map-get? multisig-groups group-id)
)

;; Check if address is group member
(define-read-only (is-group-member (group-id uint) (member principal))
    (is-some (map-get? group-members { group-id: group-id, member: member }))
)

;; Get group member details
(define-read-only (get-group-member (group-id uint) (member principal))
    (map-get? group-members { group-id: group-id, member: member })
)

;; Get minimum reputation threshold
(define-read-only (get-min-reputation-threshold)
    (ok (var-get min-reputation-threshold))
)

;; Get rating history between two signers
(define-read-only (get-rating-history (rater principal) (rated principal))
    (map-get? rating-history { rater: rater, rated: rated })
)

;; private functions

;; Calculate score boost based on response time (faster = better)
(define-private (calculate-score-boost (response-time uint))
    (if (<= response-time u10)
        u5  ;; Excellent response
        (if (<= response-time u50)
            u3  ;; Good response
            (if (<= response-time u100)
                u2  ;; Average response
                u1  ;; Slow response
            )
        )
    )
)

;; Helper function to get minimum of two values
(define-private (min (a uint) (b uint))
    (if (<= a b) a b)
)
