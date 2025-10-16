;; Keeper Contract - Off-Chain Automation Coordinator
;; Simulates Chainlink Keeper / Gelato Network functionality
;; Manages automated strategy maintenance and monitoring

(use-trait strategy-trait .strategy-trait.strategy-trait)

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-not-authorized (err u401))
(define-constant err-not-keeper (err u402))
(define-constant err-harvest-not-needed (err u403))
(define-constant err-strategy-not-registered (err u404))
(define-constant err-max-strategies-reached (err u405))

;; Maximum strategies that can be registered
(define-constant max-strategies u50)

;; Keeper configuration
(define-data-var keeper-operator principal tx-sender)
(define-data-var min-blocks-between-upkeep uint u100) ;; Minimum blocks between keeper runs
(define-data-var last-upkeep-block uint u0)

;; Track registered strategies
(define-map registered-strategies
    { strategy: principal }
    {
        active: bool,
        last-harvest: uint,
        total-harvests: uint,
        name: (string-ascii 64)
    }
)

(define-data-var strategy-count uint u0)

;; Track keeper performance
(define-data-var total-upkeep-calls uint u0)
(define-data-var total-harvests-performed uint u0)

;; ===================================
;; Keeper Management
;; ===================================

;; Register a strategy for automated maintenance
;; Only owner can register strategies
(define-public (register-strategy (strategy principal) (name (string-ascii 64)))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-not-authorized)
        (asserts! (< (var-get strategy-count) max-strategies) err-max-strategies-reached)

        (map-set registered-strategies
            { strategy: strategy }
            {
                active: true,
                last-harvest: stacks-block-height,
                total-harvests: u0,
                name: name
            }
        )

        (var-set strategy-count (+ (var-get strategy-count) u1))

        (print {
            event: "strategy-registered",
            strategy: strategy,
            name: name,
            block: stacks-block-height
        })

        (ok true)
    )
)

;; Deactivate a strategy (stop automation)
(define-public (deactivate-strategy (strategy principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-not-authorized)

        (match (map-get? registered-strategies { strategy: strategy })
            strategy-data
            (begin
                (map-set registered-strategies
                    { strategy: strategy }
                    (merge strategy-data { active: false })
                )
                (ok true)
            )
            err-strategy-not-registered
        )
    )
)

;; Reactivate a strategy
(define-public (activate-strategy (strategy principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-not-authorized)

        (match (map-get? registered-strategies { strategy: strategy })
            strategy-data
            (begin
                (map-set registered-strategies
                    { strategy: strategy }
                    (merge strategy-data { active: true })
                )
                (ok true)
            )
            err-strategy-not-registered
        )
    )
)

;; ===================================
;; Keeper Upkeep Functions
;; ===================================

;; Check if upkeep is needed (read-only, called by off-chain keeper)
;; Returns list of strategies that need harvest
(define-read-only (check-upkeep)
    (ok {
        upkeep-needed: (>= (- stacks-block-height (var-get last-upkeep-block)) (var-get min-blocks-between-upkeep)),
        current-block: stacks-block-height,
        last-upkeep-block: (var-get last-upkeep-block)
    })
)

;; Check if specific strategy needs harvest
(define-public (check-strategy-upkeep (strategy <strategy-trait>))
    (let
        (
            (strategy-principal (contract-of strategy))
        )
        (match (map-get? registered-strategies { strategy: strategy-principal })
            strategy-data
            (if (get active strategy-data)
                (contract-call? strategy harvest-trigger)
                (ok false)
            )
            (ok false)
        )
    )
)

;; Perform upkeep for a specific strategy
;; Callable by keeper operator or owner
(define-public (perform-upkeep (strategy <strategy-trait>))
    (let
        (
            (strategy-principal (contract-of strategy))
            (caller-is-keeper (is-eq tx-sender (var-get keeper-operator)))
            (caller-is-owner (is-eq tx-sender contract-owner))
        )
        ;; Authorization: only keeper or owner
        (asserts! (or caller-is-keeper caller-is-owner) err-not-keeper)

        ;; Check if strategy is registered and active
        (match (map-get? registered-strategies { strategy: strategy-principal })
            strategy-data
            (begin
                (asserts! (get active strategy-data) err-strategy-not-registered)

                ;; Check if harvest is needed
                (asserts! (unwrap! (contract-call? strategy harvest-trigger) err-harvest-not-needed) err-harvest-not-needed)

                ;; Perform harvest
                (try! (contract-call? strategy harvest))

                ;; Update strategy stats
                (map-set registered-strategies
                    { strategy: strategy-principal }
                    (merge strategy-data {
                        last-harvest: stacks-block-height,
                        total-harvests: (+ (get total-harvests strategy-data) u1)
                    })
                )

                ;; Update keeper stats
                (var-set total-harvests-performed (+ (var-get total-harvests-performed) u1))
                (var-set last-upkeep-block stacks-block-height)

                (print {
                    event: "upkeep-performed",
                    strategy: strategy-principal,
                    block: stacks-block-height,
                    caller: tx-sender
                })

                (ok true)
            )
            err-strategy-not-registered
        )
    )
)

;; Batch upkeep for multiple strategies
;; Note: Clarity doesn't support dynamic trait lists, so this is a simplified version
;; In production, the off-chain keeper would call perform-upkeep individually for each strategy
(define-public (batch-upkeep (strategy1 <strategy-trait>) (strategy2 <strategy-trait>))
    (begin
        ;; Attempt to harvest strategy1
        (match (perform-upkeep strategy1)
            success true
            error true ;; Continue even if one fails
        )

        ;; Attempt to harvest strategy2
        (match (perform-upkeep strategy2)
            success true
            error true
        )

        (var-set total-upkeep-calls (+ (var-get total-upkeep-calls) u1))
        (ok true)
    )
)

;; ===================================
;; Read-Only Functions (for monitoring)
;; ===================================

;; Get strategy status
(define-read-only (get-strategy-status (strategy principal))
    (ok (map-get? registered-strategies { strategy: strategy }))
)

;; Get keeper stats
(define-read-only (get-keeper-stats)
    (ok {
        keeper-operator: (var-get keeper-operator),
        total-strategies: (var-get strategy-count),
        total-upkeep-calls: (var-get total-upkeep-calls),
        total-harvests-performed: (var-get total-harvests-performed),
        last-upkeep-block: (var-get last-upkeep-block),
        min-blocks-between-upkeep: (var-get min-blocks-between-upkeep),
        current-block: stacks-block-height
    })
)

;; ===================================
;; Admin Functions
;; ===================================

;; Update keeper operator address
(define-public (set-keeper-operator (new-keeper principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-not-authorized)
        (var-set keeper-operator new-keeper)
        (ok true)
    )
)

;; Update minimum blocks between upkeep
(define-public (set-min-blocks-between-upkeep (new-min uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-not-authorized)
        (var-set min-blocks-between-upkeep new-min)
        (ok true)
    )
)

;; ===================================
;; Keeper Simulation Helpers
;; ===================================

;; Simulate off-chain keeper monitoring
;; In production, an off-chain service would:
;; 1. Call check-upkeep periodically
;; 2. Call check-strategy-upkeep for each registered strategy
;; 3. Call perform-upkeep for strategies that need it

(define-read-only (get-all-strategies-needing-upkeep)
    ;; In a real implementation, this would iterate through all registered strategies
    ;; For this demo, we provide a simple response format
    (ok {
        message: "Off-chain keeper should call check-strategy-upkeep for each registered strategy",
        current-block: stacks-block-height,
        min-blocks-between-upkeep: (var-get min-blocks-between-upkeep)
    })
)
