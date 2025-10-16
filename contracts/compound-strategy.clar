;; Compound Strategy - Auto-Compounding Yield Strategy
;; Simulates a strategy that automatically reinvests yields for compound growth
;; Implements the strategy-trait interface

(impl-trait .strategy-trait.strategy-trait)

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-not-authorized (err u301))
(define-constant err-insufficient-balance (err u302))
(define-constant err-zero-amount (err u303))
(define-constant err-not-vault (err u304))
(define-constant err-not-keeper (err u305))

;; Simulated APY: 12% annual with compounding (1200 basis points)
;; Higher APY than simple strategy to demonstrate compound effects
(define-constant annual-apy-bps u1200) ;; 12.00%
(define-constant bps-denominator u10000)
(define-constant blocks-per-year u52560) ;; Approximate
(define-constant compound-frequency u4380) ;; Compound every ~month (4380 blocks ~ 30 days)

;; Configuration
(define-data-var vault-address principal tx-sender)
(define-data-var keeper-address principal tx-sender)
(define-data-var underlying-asset principal .asset)

;; Strategy state
(define-data-var total-invested uint u0) ;; Principal + reinvested yields
(define-data-var last-compound-block uint u0)
(define-data-var total-deposited uint u0) ;; Original deposits (for tracking gains)
(define-data-var compound-count uint u0) ;; Number of times compounded
(define-data-var auto-compound-enabled bool true)

;; ===================================
;; Strategy Trait Implementation
;; ===================================

;; Returns the underlying asset address
(define-read-only (asset)
    (ok (var-get underlying-asset))
)

;; Returns total assets including compounded yields
(define-read-only (total-assets)
    (let
        (
            (invested (var-get total-invested))
            (pending-yield (calculate-pending-yield))
        )
        (ok (+ invested pending-yield))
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

        ;; Update state
        (var-set total-invested (+ (var-get total-invested) amount))
        (var-set total-deposited (+ (var-get total-deposited) amount))

        ;; Initialize last compound block if first deposit
        (if (is-eq (var-get last-compound-block) u0)
            (var-set last-compound-block stacks-block-height)
            true
        )

        (print {
            event: "compound-strategy-deposit",
            amount: amount,
            total-invested: (var-get total-invested),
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
            (current-total (unwrap-panic (total-assets)))
        )
        ;; Authorization: only vault can withdraw
        (asserts! (is-eq tx-sender (var-get vault-address)) err-not-vault)
        (asserts! (> amount u0) err-zero-amount)
        (asserts! (<= amount current-total) err-insufficient-balance)

        ;; Compound before withdrawal to realize all gains
        (try! (harvest))

        ;; Transfer assets from strategy to recipient
        (try! (as-contract (contract-call? .asset transfer amount (as-contract tx-sender) recipient none)))

        ;; Update total invested
        (var-set total-invested (- (var-get total-invested) amount))

        ;; Update total deposited proportionally to maintain gain tracking
        (let
            (
                (withdrawal-ratio (if (> current-total u0)
                    (/ (* amount u10000) current-total)
                    u0))
                (deposited-to-remove (/ (* (var-get total-deposited) withdrawal-ratio) u10000))
            )
            (var-set total-deposited (if (>= (var-get total-deposited) deposited-to-remove)
                (- (var-get total-deposited) deposited-to-remove)
                u0))
        )

        (print {
            event: "compound-strategy-withdraw",
            amount: amount,
            recipient: recipient,
            total-invested: (var-get total-invested),
            block: stacks-block-height
        })

        (ok amount)
    )
)

;; Harvest yields - compound the pending yield back into the strategy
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

        ;; Only compound if auto-compound is enabled and there's yield
        (begin
            (if (and (var-get auto-compound-enabled) (> pending-yield u0))
                (begin
                    ;; Reinvest the yield (simulate compounding)
                    (var-set total-invested (+ (var-get total-invested) pending-yield))
                    (var-set last-compound-block stacks-block-height)
                    (var-set compound-count (+ (var-get compound-count) u1))

                    (print {
                        event: "compound-strategy-harvest",
                        compounded-amount: pending-yield,
                        total-invested: (var-get total-invested),
                        compound-count: (var-get compound-count),
                        block: stacks-block-height,
                        caller: tx-sender
                    })
                    true
                )
                true
            )
        )

        (ok (var-get total-invested))
    )
)

;; Check if harvest should be triggered (for keeper automation)
(define-read-only (harvest-trigger)
    (let
        (
            (blocks-since-compound (- stacks-block-height (var-get last-compound-block)))
            (pending-yield (calculate-pending-yield))
        )
        ;; Trigger compound if:
        ;; 1. Enough blocks have passed (time to compound)
        ;; 2. Auto-compound is enabled
        ;; 3. There's meaningful pending yield
        (ok (and
            (and
                (>= blocks-since-compound compound-frequency)
                (var-get auto-compound-enabled)
            )
            (> pending-yield u0)
        ))
    )
)

;; Emergency withdraw - return all assets to vault immediately
;; Only callable by vault
(define-public (emergency-withdraw)
    (let
        (
            (total-balance (var-get total-invested))
            (vault-addr (var-get vault-address))
        )
        ;; Authorization: only vault
        (asserts! (is-eq tx-sender vault-addr) err-not-vault)

        ;; Transfer all assets back to vault
        (try! (as-contract (contract-call? .asset transfer total-balance (as-contract tx-sender) vault-addr none)))

        ;; Reset state
        (var-set total-invested u0)
        (var-set total-deposited u0)
        (var-set compound-count u0)

        (print {
            event: "compound-strategy-emergency-withdraw",
            amount: total-balance,
            block: stacks-block-height
        })

        (ok total-balance)
    )
)

;; ===================================
;; Internal Helper Functions
;; ===================================

;; Calculate pending yield based on invested amount (including previous compounds)
;; Formula: yield = invested * apy * (blocks_elapsed / blocks_per_year)
;; Note: This compounds on the total invested amount, not just original principal
(define-read-only (calculate-pending-yield)
    (let
        (
            (invested (var-get total-invested))
            (blocks-elapsed (- stacks-block-height (var-get last-compound-block)))
        )
        (if (or (is-eq invested u0) (is-eq blocks-elapsed u0))
            u0
            ;; yield = (invested * apy_bps * blocks_elapsed) / (bps_denominator * blocks_per_year)
            (/ (* (* invested annual-apy-bps) blocks-elapsed) (* bps-denominator blocks-per-year))
        )
    )
)

;; Calculate total gains (invested - deposited)
(define-read-only (calculate-total-gains)
    (let
        (
            (invested (var-get total-invested))
            (deposited (var-get total-deposited))
            (pending (calculate-pending-yield))
            (total (+ invested pending))
        )
        (if (> total deposited)
            (- total deposited)
            u0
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

;; Enable/disable auto-compounding (only owner)
(define-public (set-auto-compound (enabled bool))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-not-authorized)
        (var-set auto-compound-enabled enabled)
        (ok true)
    )
)

;; Get strategy info (for monitoring)
(define-read-only (get-strategy-info)
    (ok {
        total-invested: (var-get total-invested),
        total-deposited: (var-get total-deposited),
        total-gains: (calculate-total-gains),
        pending-yield: (calculate-pending-yield),
        compound-count: (var-get compound-count),
        last-compound-block: (var-get last-compound-block),
        blocks-since-compound: (- stacks-block-height (var-get last-compound-block)),
        compound-frequency: compound-frequency,
        auto-compound-enabled: (var-get auto-compound-enabled),
        annual-apy-bps: annual-apy-bps
    })
)
