;; Simple Yield Strategy - Demo Strategy with Simulated APY
;; Simulates yield generation through time-based accrual
;; Implements the strategy-trait interface

(impl-trait .strategy-trait.strategy-trait)

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-not-authorized (err u201))
(define-constant err-insufficient-balance (err u202))
(define-constant err-zero-amount (err u203))
(define-constant err-not-vault (err u204))
(define-constant err-not-keeper (err u205))

;; Simulated APY: 10% annual (1000 basis points)
;; In production, this would come from actual DeFi protocol yields
(define-constant annual-apy-bps u1000) ;; 10.00%
(define-constant bps-denominator u10000)
(define-constant blocks-per-year u52560) ;; Approximate: ~10 min blocks, ~6 blocks/hour, 8760 hours/year

;; Configuration
(define-data-var vault-address principal tx-sender)
(define-data-var keeper-address principal tx-sender)
(define-data-var underlying-asset principal .asset)

;; Strategy state
(define-data-var total-assets-deposited uint u0)
(define-data-var last-harvest-block uint u0)
(define-data-var accumulated-yield uint u0)
(define-data-var harvest-threshold uint u1000) ;; Minimum blocks between harvests

;; ===================================
;; Strategy Trait Implementation
;; ===================================

;; Returns the underlying asset address
(define-read-only (asset)
    (ok (var-get underlying-asset))
)

;; Returns total assets including accrued yield
(define-read-only (total-assets)
    (let
        (
            (deposited (var-get total-assets-deposited))
            (current-yield (calculate-pending-yield))
        )
        (ok (+ deposited current-yield (var-get accumulated-yield)))
    )
)

;; Get vault address
(define-read-only (vault)
    (ok (var-get vault-address))
)

;; Get keeper address
(define-read-only (keeper)
    (ok (var-get keeper-address))
)

;; Deposit assets from vault into strategy
;; Only callable by vault
(define-public (deposit (amount uint))
    (begin
        ;; Authorization: only vault can deposit
        (asserts! (is-eq tx-sender (var-get vault-address)) err-not-vault)
        (asserts! (> amount u0) err-zero-amount)

        ;; Transfer assets from vault to strategy
        (try! (contract-call? .asset transfer amount tx-sender (as-contract tx-sender) none))

        ;; Update total assets
        (var-set total-assets-deposited (+ (var-get total-assets-deposited) amount))

        ;; Initialize last harvest block if first deposit
        (if (is-eq (var-get last-harvest-block) u0)
            (var-set last-harvest-block stacks-block-height)
            true
        )

        (print {
            event: "strategy-deposit",
            amount: amount,
            total-assets: (var-get total-assets-deposited),
            block: stacks-block-height
        })

        (ok true)
    )
)

;; Withdraw assets from strategy back to vault
;; Only callable by vault
(define-public (withdraw (amount uint) (recipient principal))
    (let
        (
            (current-balance (var-get total-assets-deposited))
            (pending-yield (calculate-pending-yield))
            (total-available (+ current-balance pending-yield (var-get accumulated-yield)))
        )
        ;; Authorization: only vault can withdraw
        (asserts! (is-eq tx-sender (var-get vault-address)) err-not-vault)
        (asserts! (> amount u0) err-zero-amount)
        (asserts! (<= amount total-available) err-insufficient-balance)

        ;; Harvest before withdrawal to realize gains
        (try! (harvest))

        ;; Transfer assets from strategy to recipient
        (try! (as-contract (contract-call? .asset transfer amount (as-contract tx-sender) recipient none)))

        ;; Update total assets (deduct from deposited, then from yield if needed)
        (let
            (
                (new-deposited (if (>= current-balance amount)
                    (- current-balance amount)
                    u0))
                (withdrawn-from-yield (if (< current-balance amount)
                    (- amount current-balance)
                    u0))
            )
            (var-set total-assets-deposited new-deposited)
            (var-set accumulated-yield (if (> withdrawn-from-yield u0)
                (- (var-get accumulated-yield) withdrawn-from-yield)
                (var-get accumulated-yield)))
        )

        (print {
            event: "strategy-withdraw",
            amount: amount,
            recipient: recipient,
            total-assets: (var-get total-assets-deposited),
            block: stacks-block-height
        })

        (ok amount)
    )
)

;; Harvest yields - simulate yield collection and compound
;; Callable by keeper or vault
(define-public (harvest)
    (let
        (
            (pending-yield (calculate-pending-yield))
            (caller-is-keeper (is-eq tx-sender (var-get keeper-address)))
            (caller-is-vault (is-eq tx-sender (var-get vault-address)))
        )
        ;; Authorization: only keeper or vault
        (asserts! (or caller-is-keeper caller-is-vault) err-not-keeper)

        ;; Accumulate the pending yield
        (var-set accumulated-yield (+ (var-get accumulated-yield) pending-yield))

        ;; Reset harvest timestamp
        (var-set last-harvest-block stacks-block-height)

        (print {
            event: "strategy-harvest",
            pending-yield: pending-yield,
            accumulated-yield: (var-get accumulated-yield),
            total-assets: (+ (var-get total-assets-deposited) (var-get accumulated-yield)),
            block: stacks-block-height,
            caller: tx-sender
        })

        (ok (+ (var-get total-assets-deposited) (var-get accumulated-yield)))
    )
)

;; Check if harvest should be triggered (for keeper automation)
(define-read-only (harvest-trigger)
    (let
        (
            (blocks-since-harvest (- stacks-block-height (var-get last-harvest-block)))
            (pending-yield (calculate-pending-yield))
        )
        ;; Trigger harvest if:
        ;; 1. Enough blocks have passed since last harvest
        ;; 2. There's meaningful pending yield (> 0)
        (ok (and
            (>= blocks-since-harvest (var-get harvest-threshold))
            (> pending-yield u0)
        ))
    )
)

;; Emergency withdraw - return all assets to vault immediately
;; Only callable by vault
(define-public (emergency-withdraw)
    (let
        (
            (total-balance (var-get total-assets-deposited))
            (vault-addr (var-get vault-address))
        )
        ;; Authorization: only vault
        (asserts! (is-eq tx-sender vault-addr) err-not-vault)

        ;; Transfer all assets back to vault
        (try! (as-contract (contract-call? .asset transfer total-balance (as-contract tx-sender) vault-addr none)))

        ;; Reset state
        (var-set total-assets-deposited u0)
        (var-set accumulated-yield u0)

        (print {
            event: "strategy-emergency-withdraw",
            amount: total-balance,
            block: stacks-block-height
        })

        (ok total-balance)
    )
)

;; ===================================
;; Internal Helper Functions
;; ===================================

;; Calculate pending yield based on time elapsed since last harvest
;; Formula: yield = principal * apy * (blocks_elapsed / blocks_per_year)
(define-read-only (calculate-pending-yield)
    (let
        (
            (principal (var-get total-assets-deposited))
            (blocks-elapsed (- stacks-block-height (var-get last-harvest-block)))
        )
        (if (or (is-eq principal u0) (is-eq blocks-elapsed u0))
            u0
            ;; yield = (principal * apy_bps * blocks_elapsed) / (bps_denominator * blocks_per_year)
            (/ (* (* principal annual-apy-bps) blocks-elapsed) (* bps-denominator blocks-per-year))
        )
    )
)

;; ===================================
;; Admin Functions
;; ===================================

;; Update keeper address (only owner)
(define-public (set-keeper (new-keeper principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-not-authorized)
        (var-set keeper-address new-keeper)
        (ok true)
    )
)

;; Update harvest threshold (only owner)
(define-public (set-harvest-threshold (new-threshold uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-not-authorized)
        (var-set harvest-threshold new-threshold)
        (ok true)
    )
)

;; Get strategy info (for monitoring)
(define-read-only (get-strategy-info)
    (ok {
        total-deposited: (var-get total-assets-deposited),
        accumulated-yield: (var-get accumulated-yield),
        pending-yield: (calculate-pending-yield),
        last-harvest-block: (var-get last-harvest-block),
        blocks-since-harvest: (- stacks-block-height (var-get last-harvest-block)),
        harvest-threshold: (var-get harvest-threshold),
        annual-apy-bps: annual-apy-bps
    })
)
