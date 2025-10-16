;; Tokenized Vault Contract - ERC-4626 Style for Stacks
;; Implements SIP-010 Fungible Token Standard + ERC-4626 Vault Functions
;; Accepts deposits of a SIP-010 asset and mints vault shares

;; Implement SIP-010 trait for vault shares
(impl-trait .sip-010-trait.sip-010-trait)

;; Use strategy trait for investment strategies
(use-trait strategy-trait .strategy-trait.strategy-trait)

;; Constants
(define-constant contract-owner tx-sender)

;; Error codes
(define-constant err-not-authorized (err u101))
(define-constant err-zero-amount (err u102))
(define-constant err-insufficient-balance (err u103))
(define-constant err-slippage (err u104))
(define-constant err-transfer-failed (err u105))
(define-constant err-division-by-zero (err u106))
(define-constant err-strategy-not-set (err u107))
(define-constant err-invalid-allocation (err u108))
(define-constant err-already-initialized (err u109))
(define-constant err-not-initialized (err u110))

;; Define vault share token
(define-fungible-token vault-shares)

;; Data variables
(define-data-var asset-contract principal tx-sender) ;; Will be set in initialize
(define-data-var total-assets-stored uint u0)
(define-data-var active-strategy (optional principal) none) ;; Currently active strategy
(define-data-var idle-assets uint u0) ;; Assets not allocated to strategy
(define-data-var initialized bool false) ;; Prevents re-initialization

;; Data maps for allowances (for withdrawal/redeem on behalf of owner)
(define-map allowances
    { owner: principal, spender: principal }
    { amount: uint }
)

;; ===================================
;; SIP-010 Standard Functions
;; ===================================

(define-public (transfer (amount uint) (sender principal) (recipient principal) (memo (optional (buff 34))))
    (begin
        (asserts! (is-eq tx-sender sender) err-not-authorized)
        (try! (ft-transfer? vault-shares amount sender recipient))
        (match memo to-print (print to-print) 0x)
        (ok true)
    )
)

(define-read-only (get-name)
    (ok "Vault Shares")
)

(define-read-only (get-symbol)
    (ok "vSHARE")
)

(define-read-only (get-decimals)
    (ok u8)
)

(define-read-only (get-balance (who principal))
    (ok (ft-get-balance vault-shares who))
)

(define-read-only (get-total-supply)
    (ok (ft-get-supply vault-shares))
)

(define-read-only (get-token-uri)
    (ok none)
)

;; ===================================
;; Initialization
;; ===================================

;; Initialize the vault with the underlying asset
;; Can only be called once by the contract owner
(define-public (initialize (underlying-asset principal))
    (begin
        (asserts! (not (var-get initialized)) err-already-initialized)
        (asserts! (is-eq tx-sender contract-owner) err-not-authorized)

        (var-set asset-contract underlying-asset)
        (var-set initialized true)

        (print {
            event: "vault-initialized",
            underlying-asset: underlying-asset,
            owner: contract-owner
        })

        (ok true)
    )
)

;; ===================================
;; ERC-4626 Core Functions
;; ===================================

;; Returns the address of the underlying asset
(define-read-only (asset)
    (ok (var-get asset-contract))
)

;; Returns total amount of underlying assets held by vault
(define-read-only (total-assets)
    (ok (var-get total-assets-stored))
)

;; Convert asset amount to share amount
(define-read-only (convert-to-shares (assets uint))
    (let
        (
            (supply (ft-get-supply vault-shares))
            (total-asset-balance (var-get total-assets-stored))
        )
        (if (is-eq supply u0)
            ;; If no shares exist, 1:1 ratio
            (ok assets)
            ;; Otherwise: shares = assets * totalSupply / totalAssets
            (if (is-eq total-asset-balance u0)
                (ok assets)
                (ok (/ (* assets supply) total-asset-balance))
            )
        )
    )
)

;; Convert share amount to asset amount
(define-read-only (convert-to-assets (shares uint))
    (let
        (
            (supply (ft-get-supply vault-shares))
            (total-asset-balance (var-get total-assets-stored))
        )
        (if (is-eq supply u0)
            ;; If no shares exist, 1:1 ratio
            (ok shares)
            ;; Otherwise: assets = shares * totalAssets / totalSupply
            (ok (/ (* shares total-asset-balance) supply))
        )
    )
)

;; Maximum amount of assets that can be deposited
(define-read-only (max-deposit (receiver principal))
    (ok u340282366920938463463374607431768211455) ;; Max uint
)

;; Maximum amount of shares that can be minted
(define-read-only (max-mint (receiver principal))
    (ok u340282366920938463463374607431768211455) ;; Max uint
)

;; Maximum amount of assets that can be withdrawn by owner
(define-read-only (max-withdraw (owner principal))
    (let
        (
            (shares-balance (ft-get-balance vault-shares owner))
        )
        (convert-to-assets shares-balance)
    )
)

;; Maximum amount of shares that can be redeemed by owner
(define-read-only (max-redeem (owner principal))
    (ok (ft-get-balance vault-shares owner))
)

;; Preview how many shares would be minted for assets
(define-read-only (preview-deposit (assets uint))
    (convert-to-shares assets)
)

;; Preview how many assets would be required to mint shares
(define-read-only (preview-mint (shares uint))
    (convert-to-assets shares)
)

;; Preview how many shares would be burned for assets
(define-read-only (preview-withdraw (assets uint))
    (convert-to-shares assets)
)

;; Preview how many assets would be received for shares
(define-read-only (preview-redeem (shares uint))
    (convert-to-assets shares)
)

;; ===================================
;; ERC-4626 Deposit/Mint Functions
;; ===================================

;; Deposit assets and receive shares
;; @param assets: amount of underlying asset to deposit
;; @param receiver: principal to receive the vault shares
;; @param min-shares: minimum shares to receive (slippage protection)
;; @returns: amount of shares minted
(define-public (deposit (assets uint) (receiver principal) (min-shares uint))
    (let
        (
            (shares-to-mint (unwrap! (convert-to-shares assets) err-division-by-zero))
            (asset-principal (var-get asset-contract))
        )
        ;; Validations
        (asserts! (var-get initialized) err-not-initialized)
        (asserts! (> assets u0) err-zero-amount)
        (asserts! (>= shares-to-mint min-shares) err-slippage)

        ;; Transfer assets from sender to vault using dynamic contract-call
        (try! (contract-call? 'ST1F7QA2MDF17S807EPA36TSS8AMEFY4KA9TVGWXT.sbtc-token transfer assets tx-sender (as-contract tx-sender) none))

        ;; Mint shares to receiver
        (try! (ft-mint? vault-shares shares-to-mint receiver))

        ;; Update total assets and idle assets
        (var-set total-assets-stored (+ (var-get total-assets-stored) assets))
        (var-set idle-assets (+ (var-get idle-assets) assets))

        ;; Return shares minted
        (ok shares-to-mint)
    )
)

;; Mint exact amount of shares by depositing assets
;; @param shares: exact amount of shares to mint
;; @param receiver: principal to receive the shares
;; @param max-assets: maximum assets willing to deposit (slippage protection)
;; @returns: amount of assets deposited
(define-public (mint (shares uint) (receiver principal) (max-assets uint))
    (let
        (
            (assets-required (unwrap! (convert-to-assets shares) err-division-by-zero))
        )
        ;; Validations
        (asserts! (> shares u0) err-zero-amount)
        (asserts! (<= assets-required max-assets) err-slippage)

        ;; Transfer assets from sender to vault
        (try! (contract-call? .asset transfer assets-required tx-sender (as-contract tx-sender) none))

        ;; Mint exact shares to receiver
        (try! (ft-mint? vault-shares shares receiver))

        ;; Update total assets and idle assets
        (var-set total-assets-stored (+ (var-get total-assets-stored) assets-required))
        (var-set idle-assets (+ (var-get idle-assets) assets-required))

        ;; Return assets deposited
        (ok assets-required)
    )
)

;; ===================================
;; ERC-4626 Withdraw/Redeem Functions
;; ===================================

;; Withdraw exact amount of assets by burning shares
;; @param assets: exact amount of assets to withdraw
;; @param receiver: principal to receive the assets
;; @param owner: principal who owns the shares (for allowance support)
;; @param max-shares: maximum shares willing to burn (slippage protection)
;; @returns: amount of shares burned
(define-public (withdraw (assets uint) (receiver principal) (owner principal) (max-shares uint))
    (let
        (
            (shares-to-burn (unwrap! (convert-to-shares assets) err-division-by-zero))
        )
        ;; Validations
        (asserts! (> assets u0) err-zero-amount)
        (asserts! (<= shares-to-burn max-shares) err-slippage)

        ;; Check authorization
        (if (is-eq tx-sender owner)
            true
            (begin
                (asserts! (>= (default-to u0 (get amount (map-get? allowances { owner: owner, spender: tx-sender }))) shares-to-burn) err-not-authorized)
                ;; Decrease allowance
                (map-set allowances
                    { owner: owner, spender: tx-sender }
                    { amount: (- (default-to u0 (get amount (map-get? allowances { owner: owner, spender: tx-sender }))) shares-to-burn) }
                )
            )
        )

        ;; Check sufficient balance
        (asserts! (>= (ft-get-balance vault-shares owner) shares-to-burn) err-insufficient-balance)

        ;; Burn shares from owner
        (try! (ft-burn? vault-shares shares-to-burn owner))

        ;; Transfer assets to receiver
        (try! (as-contract (contract-call? .asset transfer assets (as-contract tx-sender) receiver none)))

        ;; Update total assets and idle assets
        (var-set total-assets-stored (- (var-get total-assets-stored) assets))
        (var-set idle-assets (- (var-get idle-assets) assets))

        ;; Return shares burned
        (ok shares-to-burn)
    )
)

;; Redeem exact amount of shares for assets
;; @param shares: exact amount of shares to burn
;; @param receiver: principal to receive the assets
;; @param owner: principal who owns the shares (for allowance support)
;; @param min-assets: minimum assets to receive (slippage protection)
;; @returns: amount of assets received
(define-public (redeem (shares uint) (receiver principal) (owner principal) (min-assets uint))
    (let
        (
            (assets-to-withdraw (unwrap! (convert-to-assets shares) err-division-by-zero))
        )
        ;; Validations
        (asserts! (> shares u0) err-zero-amount)
        (asserts! (>= assets-to-withdraw min-assets) err-slippage)

        ;; Check authorization
        (if (is-eq tx-sender owner)
            true
            (begin
                (asserts! (>= (default-to u0 (get amount (map-get? allowances { owner: owner, spender: tx-sender }))) shares) err-not-authorized)
                ;; Decrease allowance
                (map-set allowances
                    { owner: owner, spender: tx-sender }
                    { amount: (- (default-to u0 (get amount (map-get? allowances { owner: owner, spender: tx-sender }))) shares) }
                )
            )
        )

        ;; Check sufficient balance
        (asserts! (>= (ft-get-balance vault-shares owner) shares) err-insufficient-balance)

        ;; Burn shares from owner
        (try! (ft-burn? vault-shares shares owner))

        ;; Transfer assets to receiver
        (try! (as-contract (contract-call? .asset transfer assets-to-withdraw (as-contract tx-sender) receiver none)))

        ;; Update total assets and idle assets
        (var-set total-assets-stored (- (var-get total-assets-stored) assets-to-withdraw))
        (var-set idle-assets (- (var-get idle-assets) assets-to-withdraw))

        ;; Return assets received
        (ok assets-to-withdraw)
    )
)

;; ===================================
;; Allowance Management (for withdraw/redeem on behalf)
;; ===================================

;; Approve spender to withdraw/redeem shares on behalf of owner
(define-public (approve (spender principal) (amount uint))
    (begin
        (map-set allowances
            { owner: tx-sender, spender: spender }
            { amount: amount }
        )
        (ok true)
    )
)

;; Get current allowance
(define-read-only (allowance (owner principal) (spender principal))
    (ok (default-to u0 (get amount (map-get? allowances { owner: owner, spender: spender }))))
)

;; ===================================
;; Strategy Management
;; ===================================

;; Set the active strategy for the vault
;; Only owner can set strategy
(define-public (set-strategy (strategy <strategy-trait>))
    (let
        (
            (strategy-principal (contract-of strategy))
        )
        (asserts! (is-eq tx-sender contract-owner) err-not-authorized)

        ;; Verify strategy uses the same underlying asset
        (asserts! (is-eq (unwrap! (contract-call? strategy asset) err-strategy-not-set) (var-get asset-contract)) err-invalid-allocation)

        (var-set active-strategy (some strategy-principal))

        (print {
            event: "strategy-set",
            strategy: strategy-principal,
            block: stacks-block-height
        })

        (ok true)
    )
)

;; Remove active strategy
(define-public (remove-strategy)
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-not-authorized)
        (var-set active-strategy none)
        (ok true)
    )
)

;; Allocate idle assets to the active strategy
;; Only owner can allocate
(define-public (allocate-to-strategy (amount uint) (strategy <strategy-trait>))
    (let
        (
            (strategy-principal (contract-of strategy))
        )
        (asserts! (is-eq tx-sender contract-owner) err-not-authorized)
        (asserts! (> amount u0) err-zero-amount)

        ;; Verify this is the active strategy
        (asserts! (is-eq (var-get active-strategy) (some strategy-principal)) err-strategy-not-set)

        ;; Verify we have enough idle assets
        (asserts! (<= amount (var-get idle-assets)) err-insufficient-balance)

        ;; Transfer assets from vault to strategy
        (try! (as-contract (contract-call? .asset transfer amount (as-contract tx-sender) strategy-principal none)))

        ;; Deposit into strategy
        (try! (contract-call? strategy deposit amount))

        ;; Update idle assets
        (var-set idle-assets (- (var-get idle-assets) amount))

        (print {
            event: "allocated-to-strategy",
            strategy: strategy-principal,
            amount: amount,
            idle-assets: (var-get idle-assets),
            block: stacks-block-height
        })

        (ok true)
    )
)

;; Withdraw assets from strategy back to vault
;; Only owner can withdraw from strategy
(define-public (withdraw-from-strategy (amount uint) (strategy <strategy-trait>))
    (let
        (
            (strategy-principal (contract-of strategy))
        )
        (asserts! (is-eq tx-sender contract-owner) err-not-authorized)
        (asserts! (> amount u0) err-zero-amount)

        ;; Verify this is the active strategy
        (asserts! (is-eq (var-get active-strategy) (some strategy-principal)) err-strategy-not-set)

        ;; Withdraw from strategy back to vault
        (let
            (
                (withdrawn-amount (unwrap! (contract-call? strategy withdraw amount (as-contract tx-sender)) err-transfer-failed))
            )

            ;; Update idle assets
            (var-set idle-assets (+ (var-get idle-assets) withdrawn-amount))

            (print {
                event: "withdrawn-from-strategy",
                strategy: strategy-principal,
                amount: withdrawn-amount,
                idle-assets: (var-get idle-assets),
                block: stacks-block-height
            })

            (ok withdrawn-amount)
        )
    )
)

;; Get total assets including strategy holdings
;; This overrides the simple total-assets calculation to include strategy assets
(define-read-only (total-assets-with-strategy)
    (match (var-get active-strategy)
        strategy-addr
            ;; If strategy is set, we need to query it for total assets
            ;; For simplicity in this demo, we use the stored value
            ;; In production, this would call the strategy's total-assets function
            (ok (+ (var-get idle-assets) (var-get total-assets-stored)))
        ;; No strategy, just use vault's assets
        (ok (var-get total-assets-stored))
    )
)

;; Get vault info including strategy
(define-read-only (get-vault-info)
    (ok {
        total-assets: (var-get total-assets-stored),
        idle-assets: (var-get idle-assets),
        active-strategy: (var-get active-strategy),
        total-shares: (ft-get-supply vault-shares),
        underlying-asset: (var-get asset-contract)
    })
)
