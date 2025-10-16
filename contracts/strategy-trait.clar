;; Strategy Trait - Interface for Vault Investment Strategies
;; Defines the standard interface that all strategies must implement
;; Inspired by ERC-4626 and Yearn Finance strategy patterns

(define-trait strategy-trait
    (
        ;; Returns the address of the underlying asset (SIP-010 token) managed by this strategy
        (asset () (response principal uint))

        ;; Returns the total amount of underlying assets held by the strategy
        ;; This includes deployed assets + any earned yield
        (total-assets () (response uint uint))

        ;; Deposit assets into the strategy from the vault
        ;; Called by vault when allocating idle funds
        ;; @param amount: amount of assets to deposit
        ;; @returns: (ok true) on success
        (deposit (uint) (response bool uint))

        ;; Withdraw assets from the strategy back to the vault
        ;; Called by vault when users redeem shares
        ;; @param amount: amount of assets to withdraw
        ;; @param recipient: principal to receive the withdrawn assets
        ;; @returns: (ok amount-withdrawn) on success
        (withdraw (uint principal) (response uint uint))

        ;; Harvest yields and report gains/losses
        ;; Called by off-chain keeper to trigger yield collection
        ;; @returns: (ok total-assets-after-harvest)
        (harvest () (response uint uint))

        ;; Check if harvest should be called (for keeper automation)
        ;; @returns: true if harvest is needed, false otherwise
        (harvest-trigger () (response bool uint))

        ;; Get the address of the vault that owns this strategy
        (vault () (response principal uint))

        ;; Get the address of the keeper authorized to call permissioned functions
        (keeper () (response principal uint))

        ;; Emergency withdraw all assets back to vault
        ;; Only callable by vault in emergency situations
        ;; @returns: (ok amount-withdrawn)
        (emergency-withdraw () (response uint uint))
    )
)
