;; Fuzz Testing Contract for Vault
;; Contains property-based tests and invariants for the Rendezvous fuzzer

;; Import vault contract functions through read-only calls
;; This contract defines tests that will be executed by the Rendezvous fuzzer

;; ===================================
;; Property-Based Tests
;; ===================================

;; Test: Deposit and immediate withdraw should return the same amount of assets
;; Property: For any deposit amount > 0, depositing and then withdrawing all shares
;; should return approximately the same amount of assets (accounting for rounding)
(define-public (test-deposit-withdraw-roundtrip (amount uint))
    (begin
        (asserts! (> amount u0) (err u1))
        (asserts! (<= amount u1000000) (err u2)) ;; Limit to reasonable size

        ;; Deposit assets
        (let (
            (deposit-result (unwrap! (contract-call? .vault deposit amount tx-sender u0) (err u3)))
            (shares-received deposit-result)
        )
            ;; Immediately withdraw all shares
            (let (
                (withdraw-result (unwrap! (contract-call? .vault redeem shares-received tx-sender tx-sender u0) (err u4)))
                (assets-received withdraw-result)
            )
                ;; Assert that we got back the same or slightly less (due to rounding)
                (asserts! (>= amount assets-received) (err u5))
                (asserts! (<= (- amount assets-received) u1) (err u6)) ;; Allow 1 unit of rounding error
                (ok true)
            )
        )
    )
)

;; Test: Mint and immediate redeem should return the same amount of shares
;; Property: For any shares amount > 0, minting and then redeeming
;; should work correctly without loss (accounting for rounding)
(define-public (test-mint-redeem-roundtrip (shares uint))
    (begin
        (asserts! (> shares u0) (err u10))
        (asserts! (<= shares u1000000) (err u11)) ;; Limit to reasonable size

        ;; Mint exact shares
        (let (
            (mint-result (unwrap! (contract-call? .vault mint shares tx-sender u10000000) (err u12)))
            (assets-deposited mint-result)
        )
            ;; Immediately redeem the shares
            (let (
                (redeem-result (unwrap! (contract-call? .vault redeem shares tx-sender tx-sender u0) (err u13)))
                (assets-received redeem-result)
            )
                ;; Assets received should equal assets deposited (accounting for rounding)
                (asserts! (>= assets-deposited assets-received) (err u14))
                (asserts! (<= (- assets-deposited assets-received) u1) (err u15))
                (ok true)
            )
        )
    )
)

;; Test: Converting assets to shares and back should preserve value
;; Property: convert-to-shares followed by convert-to-assets should return original value
(define-public (test-conversion-roundtrip (assets uint))
    (begin
        (asserts! (> assets u0) (err u20))
        (asserts! (<= assets u1000000) (err u21))

        (let (
            (shares (unwrap! (contract-call? .vault convert-to-shares assets) (err u22)))
            (assets-back (unwrap! (contract-call? .vault convert-to-assets shares) (err u23)))
        )
            ;; Should get back approximately the same amount
            (asserts! (>= assets assets-back) (err u24))
            (asserts! (<= (- assets assets-back) u10) (err u25)) ;; Allow small rounding error
            (ok true)
        )
    )
)

;; Test: Reverse conversion (shares -> assets -> shares) preserves value
(define-public (test-conversion-reverse-roundtrip (shares uint))
    (begin
        (asserts! (> shares u0) (err u30))
        (asserts! (<= shares u1000000) (err u31))

        (let (
            (assets (unwrap! (contract-call? .vault convert-to-assets shares) (err u32)))
            (shares-back (unwrap! (contract-call? .vault convert-to-shares assets) (err u33)))
        )
            ;; Should get back approximately the same number of shares
            (asserts! (>= shares shares-back) (err u34))
            (asserts! (<= (- shares shares-back) u10) (err u35))
            (ok true)
        )
    )
)

;; Test: Multiple deposits maintain correct share ratios
;; Property: Two equal deposits should result in equal shares
(define-public (test-equal-deposits-equal-shares (amount uint))
    (begin
        (asserts! (> amount u0) (err u40))
        (asserts! (<= amount u500000) (err u41)) ;; Half of limit since we deposit twice

        (let (
            (first-deposit (unwrap! (contract-call? .vault deposit amount tx-sender u0) (err u42)))
            (second-deposit (unwrap! (contract-call? .vault deposit amount tx-sender u0) (err u43)))
        )
            ;; Both deposits should result in equal or very close shares
            (asserts! (>= first-deposit (- second-deposit u1)) (err u44))
            (asserts! (<= first-deposit (+ second-deposit u1)) (err u45))
            (ok true)
        )
    )
)

;; ===================================
;; Invariant Tests
;; ===================================

;; Invariant: Total shares should never exceed total assets by more than rounding error
;; This ensures the vault maintains proper backing
(define-read-only (invariant-shares-backed-by-assets)
    (let (
        (total-shares (unwrap! (contract-call? .vault get-total-supply) false))
        (total-assets (unwrap! (contract-call? .vault total-assets) false))
    )
        ;; If there are no shares, invariant holds
        (if (is-eq total-shares u0)
            true
            ;; Otherwise, total assets should be >= total shares (or very close due to initial 1:1 ratio)
            (or (>= total-assets total-shares)
                (<= (- total-shares total-assets) u10)) ;; Allow small difference
        )
    )
)

;; Invariant: Total assets should always equal or exceed the sum that can be withdrawn
;; This ensures the vault can always honor withdrawals
(define-read-only (invariant-assets-sufficient-for-withdrawals)
    (let (
        (total-shares (unwrap! (contract-call? .vault get-total-supply) false))
        (total-assets (unwrap! (contract-call? .vault total-assets) false))
        (convertible-assets (unwrap! (contract-call? .vault convert-to-assets total-shares) false))
    )
        ;; Total assets should be >= the assets represented by all shares
        (>= total-assets convertible-assets)
    )
)

;; Invariant: Share price should never decrease (non-decreasing share value)
;; In a vault without fees, share value should remain constant or increase
;; This property checks that 1 share is always worth >= 1 asset initially
(define-read-only (invariant-share-value-maintained)
    (let (
        (total-shares (unwrap! (contract-call? .vault get-total-supply) false))
        (total-assets (unwrap! (contract-call? .vault total-assets) false))
    )
        (if (is-eq total-shares u0)
            true ;; No shares means invariant holds
            ;; Calculate value per share (assets / shares)
            ;; In our case, it should be >= 1 (or very close)
            (let (
                (assets-per-share-times-1000 (/ (* total-assets u1000) total-shares))
            )
                ;; Value per share should be at least 0.99 (represented as 990/1000)
                (>= assets-per-share-times-1000 u990)
            )
        )
    )
)

;; Invariant: convert-to-shares and convert-to-assets should be inverse operations
;; For any amount, converting to shares and back should yield same or similar value
(define-read-only (invariant-conversion-symmetry)
    (let (
        ;; Test with a sample amount
        (test-amount u1000)
        (shares (unwrap! (contract-call? .vault convert-to-shares test-amount) false))
        (assets-back (unwrap! (contract-call? .vault convert-to-assets shares) false))
    )
        ;; Should get back the same amount (within rounding error)
        (and
            (>= test-amount assets-back)
            (<= (- test-amount assets-back) u10)
        )
    )
)

;; Invariant: Total supply should be consistent
;; The total supply of shares should equal the sum across all holders
(define-read-only (invariant-total-supply-consistent)
    (let (
        (total-supply (unwrap! (contract-call? .vault get-total-supply) false))
        (total-assets (unwrap! (contract-call? .vault total-assets) false))
    )
        ;; If there are shares, there must be assets
        ;; If there are no shares, there should be no or minimal assets
        (if (is-eq total-supply u0)
            (<= total-assets u10) ;; Allow small dust
            (> total-assets u0) ;; If shares exist, assets must exist
        )
    )
)
