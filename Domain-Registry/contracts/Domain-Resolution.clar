;; ENS-like Name Service Smart Contract
;; A decentralized naming service for the Stacks blockchain

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-registered (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-expired (err u104))
(define-constant err-invalid-name (err u105))
(define-constant err-insufficient-payment (err u106))
(define-constant err-name-too-short (err u107))
(define-constant err-name-too-long (err u108))
(define-constant err-in-grace-period (err u109))
(define-constant err-transfer-failed (err u110))
(define-constant err-invalid-principal (err u111))
(define-constant err-invalid-amount (err u112))

;; Minimum and maximum name length
(define-constant min-name-length u3)
(define-constant max-name-length u64)

;; Registration and renewal periods (in blocks)
(define-constant registration-period u52560) ;; ~1 year assuming 10 min blocks
(define-constant grace-period u5256) ;; ~36 days grace period
(define-constant min-registration-blocks u144) ;; ~1 day minimum

;; Pricing (in microSTX)
(define-constant base-price u1000000) ;; 1 STX for standard names
(define-constant premium-price u10000000) ;; 10 STX for premium (short) names

;; Data Variables
(define-data-var treasury principal contract-owner)
(define-data-var price-multiplier uint u100) ;; Percentage (100 = 1x)

;; Data Maps
;; Main name registry: name -> owner info
(define-map name-registry
    { name: (string-ascii 64) }
    {
        owner: principal,
        registered-at: uint,
        expires-at: uint,
        resolver: principal
    }
)

;; Name resolution: name -> STX address
(define-map name-to-address
    { name: (string-ascii 64) }
    { address: principal }
)

;; Reverse resolution: address -> primary name
(define-map address-to-name
    { address: principal }
    { name: (string-ascii 64) }
)

;; Subdomain registry: (parent-name, subdomain) -> owner
(define-map subdomain-registry
    { parent: (string-ascii 64), subdomain: (string-ascii 64) }
    {
        owner: principal,
        resolver: principal
    }
)

;; Text records: name -> key -> value
(define-map text-records
    { name: (string-ascii 64), key: (string-ascii 32) }
    { value: (string-utf8 256) }
)

;; Premium names list
(define-map premium-names
    { name: (string-ascii 64) }
    { is-premium: bool }
)

;; Read-only functions

;; Check if name is valid (alphanumeric and hyphens only)
(define-read-only (is-valid-name (name (string-ascii 64)))
    (let ((name-len (len name)))
        (and 
            (>= name-len min-name-length)
            (<= name-len max-name-length)
            (> name-len u0)
        )
    )
)

;; Validate principal is not contract
(define-read-only (is-valid-principal (principal-to-check principal))
    (not (is-eq principal-to-check (as-contract tx-sender)))
)

;; Get name info
(define-read-only (get-name-info (name (string-ascii 64)))
    (map-get? name-registry { name: name })
)

;; Check if name is available
(define-read-only (is-name-available (name (string-ascii 64)))
    (let ((name-info (map-get? name-registry { name: name })))
        (match name-info
            info (>= stacks-block-height (+ (get expires-at info) grace-period))
            true
        )
    )
)

;; Check if name is expired but in grace period
(define-read-only (is-in-grace-period (name (string-ascii 64)))
    (let ((name-info (map-get? name-registry { name: name })))
        (match name-info
            info (and 
                (>= stacks-block-height (get expires-at info))
                (< stacks-block-height (+ (get expires-at info) grace-period))
            )
            false
        )
    )
)

;; Resolve name to address
(define-read-only (resolve-name (name (string-ascii 64)))
    (let ((resolution (map-get? name-to-address { name: name })))
        (match resolution
            res (some (get address res))
            none
        )
    )
)

;; Reverse resolve address to name
(define-read-only (reverse-resolve (address principal))
    (let ((resolution (map-get? address-to-name { address: address })))
        (match resolution
            res (some (get name res))
            none
        )
    )
)

;; Get text record
(define-read-only (get-text-record (name (string-ascii 64)) (key (string-ascii 32)))
    (map-get? text-records { name: name, key: key })
)

;; Get name owner
(define-read-only (get-name-owner (name (string-ascii 64)))
    (let ((name-info (map-get? name-registry { name: name })))
        (match name-info
            info (some (get owner info))
            none
        )
    )
)

;; Calculate registration price
(define-read-only (get-registration-price (name (string-ascii 64)) (duration uint))
    (let (
        (name-len (len name))
        (is-premium (default-to false (get is-premium (map-get? premium-names { name: name }))))
        (base (if (or is-premium (< name-len u5)) premium-price base-price))
        (multiplier (var-get price-multiplier))
    )
        (/ (* (* base duration) multiplier) (* u100 registration-period))
    )
)

;; Check if caller owns name
(define-read-only (is-name-owner (name (string-ascii 64)) (account principal))
    (let ((name-info (map-get? name-registry { name: name })))
        (match name-info
            info (and 
                (is-eq (get owner info) account)
                (< stacks-block-height (get expires-at info))
            )
            false
        )
    )
)

;; Public functions

;; Register a new name
(define-public (register-name (name (string-ascii 64)) (duration uint))
    (let (
        (price (get-registration-price name duration))
        (expires (+ stacks-block-height duration))
    )
        (asserts! (is-valid-name name) err-invalid-name)
        (asserts! (>= duration min-registration-blocks) err-insufficient-payment)
        (asserts! (is-name-available name) err-already-registered)
        
        ;; Transfer payment to treasury
        (try! (stx-transfer? price tx-sender (var-get treasury)))
        
        ;; Register the name
        (map-set name-registry
            { name: name }
            {
                owner: tx-sender,
                registered-at: stacks-block-height,
                expires-at: expires,
                resolver: tx-sender
            }
        )
        
        ;; Set default resolution to registrant
        (map-set name-to-address
            { name: name }
            { address: tx-sender }
        )
        
        (ok true)
    )
)

;; Renew name registration
(define-public (renew-name (name (string-ascii 64)) (duration uint))
    (let (
        (name-info (unwrap! (map-get? name-registry { name: name }) err-not-found))
        (price (get-registration-price name duration))
        (current-expiry (get expires-at name-info))
        (new-expiry (if (>= stacks-block-height current-expiry)
            (+ stacks-block-height duration)
            (+ current-expiry duration)
        ))
    )
        ;; Validate inputs
        (asserts! (is-valid-name name) err-invalid-name)
        (asserts! (>= duration min-registration-blocks) err-insufficient-payment)
        (asserts! (is-eq (get owner name-info) tx-sender) err-unauthorized)
        
        ;; Transfer payment to treasury
        (try! (stx-transfer? price tx-sender (var-get treasury)))
        
        ;; Update expiration
        (map-set name-registry
            { name: name }
            (merge name-info { expires-at: new-expiry })
        )
        
        (ok true)
    )
)

;; Transfer name ownership
(define-public (transfer-name (name (string-ascii 64)) (new-owner principal))
    (let (
        (name-info (unwrap! (map-get? name-registry { name: name }) err-not-found))
    )
        ;; Validate inputs
        (asserts! (is-valid-name name) err-invalid-name)
        (asserts! (is-valid-principal new-owner) err-invalid-principal)
        (asserts! (is-eq (get owner name-info) tx-sender) err-unauthorized)
        (asserts! (< stacks-block-height (get expires-at name-info)) err-expired)
        
        ;; Update owner
        (map-set name-registry
            { name: name }
            (merge name-info { owner: new-owner, resolver: new-owner })
        )
        
        ;; Update default resolution
        (map-set name-to-address
            { name: name }
            { address: new-owner }
        )
        
        ;; Remove old reverse resolution if it matches this name
        (match (map-get? address-to-name { address: tx-sender })
            old-name (if (is-eq (get name old-name) name)
                (map-delete address-to-name { address: tx-sender })
                true
            )
            true
        )
        
        (ok true)
    )
)

;; Set name resolution (which address the name points to)
(define-public (set-resolution (name (string-ascii 64)) (address principal))
    (let (
        (name-info (unwrap! (map-get? name-registry { name: name }) err-not-found))
    )
        ;; Validate inputs
        (asserts! (is-valid-name name) err-invalid-name)
        (asserts! (is-valid-principal address) err-invalid-principal)
        (asserts! (is-eq (get owner name-info) tx-sender) err-unauthorized)
        (asserts! (< stacks-block-height (get expires-at name-info)) err-expired)
        
        (map-set name-to-address
            { name: name }
            { address: address }
        )
        
        (ok true)
    )
)

;; Set primary name for reverse resolution
(define-public (set-primary-name (name (string-ascii 64)))
    (let (
        (name-info (unwrap! (map-get? name-registry { name: name }) err-not-found))
        (resolved-address (unwrap! (resolve-name name) err-not-found))
    )
        (asserts! (is-eq resolved-address tx-sender) err-unauthorized)
        (asserts! (< stacks-block-height (get expires-at name-info)) err-expired)
        
        (map-set address-to-name
            { address: tx-sender }
            { name: name }
        )
        
        (ok true)
    )
)

;; Set text record
(define-public (set-text-record (name (string-ascii 64)) (key (string-ascii 32)) (value (string-utf8 256)))
    (let (
        (name-info (unwrap! (map-get? name-registry { name: name }) err-not-found))
    )
        ;; Validate inputs
        (asserts! (is-valid-name name) err-invalid-name)
        (asserts! (> (len key) u0) err-invalid-name)
        (asserts! (> (len value) u0) err-invalid-name)
        (asserts! (is-eq (get owner name-info) tx-sender) err-unauthorized)
        (asserts! (< stacks-block-height (get expires-at name-info)) err-expired)
        
        (map-set text-records
            { name: name, key: key }
            { value: value }
        )
        
        (ok true)
    )
)

;; Register subdomain
(define-public (register-subdomain (parent (string-ascii 64)) (subdomain (string-ascii 64)) (owner principal))
    (let (
        (parent-info (unwrap! (map-get? name-registry { name: parent }) err-not-found))
    )
        ;; Validate inputs
        (asserts! (is-valid-name parent) err-invalid-name)
        (asserts! (is-valid-name subdomain) err-invalid-name)
        (asserts! (is-valid-principal owner) err-invalid-principal)
        (asserts! (is-eq (get owner parent-info) tx-sender) err-unauthorized)
        (asserts! (< stacks-block-height (get expires-at parent-info)) err-expired)
        (asserts! (is-none (map-get? subdomain-registry { parent: parent, subdomain: subdomain })) err-already-registered)
        
        (map-set subdomain-registry
            { parent: parent, subdomain: subdomain }
            {
                owner: owner,
                resolver: owner
            }
        )
        
        (ok true)
    )
)

;; Transfer subdomain
(define-public (transfer-subdomain (parent (string-ascii 64)) (subdomain (string-ascii 64)) (new-owner principal))
    (let (
        (subdomain-info (unwrap! (map-get? subdomain-registry { parent: parent, subdomain: subdomain }) err-not-found))
    )
        ;; Validate inputs
        (asserts! (is-valid-name parent) err-invalid-name)
        (asserts! (is-valid-name subdomain) err-invalid-name)
        (asserts! (is-valid-principal new-owner) err-invalid-principal)
        (asserts! (is-eq (get owner subdomain-info) tx-sender) err-unauthorized)
        
        (map-set subdomain-registry
            { parent: parent, subdomain: subdomain }
            (merge subdomain-info { owner: new-owner, resolver: new-owner })
        )
        
        (ok true)
    )
)

;; Admin functions

;; Set premium name
(define-public (set-premium-name (name (string-ascii 64)) (is-premium bool))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (is-valid-name name) err-invalid-name)
        (map-set premium-names { name: name } { is-premium: is-premium })
        (ok true)
    )
)

;; Update treasury address
(define-public (set-treasury (new-treasury principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (is-valid-principal new-treasury) err-invalid-principal)
        (var-set treasury new-treasury)
        (ok true)
    )
)

;; Update price multiplier
(define-public (set-price-multiplier (new-multiplier uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (> new-multiplier u0) err-insufficient-payment)
        (var-set price-multiplier new-multiplier)
        (ok true)
    )
)

;; Emergency: Withdraw STX from contract
(define-public (withdraw-stx (amount uint) (recipient principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (> amount u0) err-invalid-amount)
        (asserts! (is-valid-principal recipient) err-invalid-principal)
        (try! (as-contract (stx-transfer? amount tx-sender recipient)))
        (ok true)
    )
)