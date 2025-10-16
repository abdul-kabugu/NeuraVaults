;; Simple SIP-010 Fungible Token for Testing
;; This contract implements a basic fungible token to serve as the underlying asset for the vault

(impl-trait .sip-010-trait.sip-010-trait)

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-token-owner (err u101))

;; Define the fungible token
(define-fungible-token test-asset)

;; SIP-010 Functions

(define-public (transfer (amount uint) (sender principal) (recipient principal) (memo (optional (buff 34))))
    (begin
        (asserts! (is-eq tx-sender sender) err-not-token-owner)
        (try! (ft-transfer? test-asset amount sender recipient))
        (match memo to-print (print to-print) 0x)
        (ok true)
    )
)

(define-read-only (get-name)
    (ok "Test Asset")
)

(define-read-only (get-symbol)
    (ok "TEST")
)

(define-read-only (get-decimals)
    (ok u8)
)

(define-read-only (get-balance (who principal))
    (ok (ft-get-balance test-asset who))
)

(define-read-only (get-total-supply)
    (ok (ft-get-supply test-asset))
)

(define-read-only (get-token-uri)
    (ok none)
)

;; Mint function for testing purposes
(define-public (mint (amount uint) (recipient principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ft-mint? test-asset amount recipient)
    )
)

;; Initialize with some tokens for testing accounts (devnet addresses)
(begin
    (try! (ft-mint? test-asset u100000000 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM))  ;; deployer
    (try! (ft-mint? test-asset u100000000 'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5))  ;; wallet_1
    (try! (ft-mint? test-asset u100000000 'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG))  ;; wallet_2
    (try! (ft-mint? test-asset u100000000 'ST2JHG361ZXG51QTKY2NQCVBPPRRE2KZB1HR05NNC))  ;; wallet_3
    (try! (ft-mint? test-asset u100000000 'ST2NEB84ASENDXKYGJPQW86YXQCEFEX2ZQPG87ND))   ;; wallet_4
    (ok true)
)
